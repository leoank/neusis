# flake8: noqa
"""Compare every system, home and package of two trees of a fleet's flake.

    fleet-diff A B [--checks] [--only REGEX] [--expect FILE] [--allow-missing NAME]

A and B are each a git revision, a directory holding an exported tree, or WORKTREE (the
tracked files of the working tree as they are on disk, uncommitted edits included; with a
file git does not know outside docs/ and notes/, WORKTREE is refused: `git add -N` it).

Each tree is evaluated as a `path:` flake, so it has no `rev`; nothing is built. The roots:

    nixos-<host>, darwin-<host>, home-<user>@<host>   the configurations
    pkg-<system>-<name>                               packages.<system>.<name>
    check-<system>-<name>                             checks.<system>.<name>, with --checks

A root is EQUAL when it has the same derivation path in both trees, and nothing else counts
as equal: a derivation that holds the tree's own source path differs whenever the tree does.

For a root that differs, its two derivations are walked together, each input beside the input
of the same name, and the ones that changed in themselves are printed, not those that only
depend on one that did. --expect names the derivations allowed to be among them (one shell
pattern per line, `#` comments); their differences are printed too. --allow-missing names a
root that may be in one tree only (a shell pattern, repeatable).

Exit status: 0 when every root is in both trees and EQUAL, or differs only by derivations
--expect names; 1 otherwise; 2 when the comparison could not be made.
"""
import argparse
import collections
import concurrent.futures as cf
import difflib
import fnmatch
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time

HASH = re.compile(r"[0-9a-df-np-sv-z]{32}")
NIX = ["nix", "--extra-experimental-features", "nix-command flakes"]
NOT_BUILT = [":!docs", ":!notes"]  # an untracked file elsewhere may belong to what is compared


def die(message):
    print(message, file=sys.stderr)
    sys.exit(2)


def sh(args):
    r = subprocess.run(args, capture_output=True, text=True)
    if r.returncode != 0:
        die(f"failed: {' '.join(args)[:300]}\n{r.stderr[-3000:]}")
    return r.stdout


def export(spec, dest):
    """A directory holding the tree `spec` names."""
    if os.path.isdir(spec):
        return os.path.realpath(spec)
    repo = sh(["git", "rev-parse", "--show-toplevel"]).strip()
    os.makedirs(dest)
    if spec == "WORKTREE":
        new = sh(["git", "-C", repo, "ls-files", "-z", "--others", "--exclude-standard", "--", "."] + NOT_BUILT)
        if new:
            die("WORKTREE: untracked files would be left out; `git add -N` them:\n  "
                + "\n  ".join(new.strip("\0").split("\0")))
        for f in sh(["git", "-C", repo, "ls-files", "-z"]).split("\0"):
            src = os.path.join(repo, f)
            if not f or not os.path.lexists(src):
                continue  # deleted in the working tree
            dst = os.path.join(dest, f)
            if os.path.isdir(src) and not os.path.islink(src):
                os.makedirs(dst, exist_ok=True)  # a submodule: an empty directory, as git archive has it
                continue
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copy2(src, dst, follow_symlinks=False)
    else:
        rev = sh(["git", "-C", repo, "rev-parse", "--verify", spec + "^{commit}"]).strip()
        tar = subprocess.Popen(["git", "-C", repo, "archive", rev], stdout=subprocess.PIPE)
        subprocess.run(["tar", "-x", "-C", dest], stdin=tar.stdout, check=True)
        if tar.wait() != 0:
            die(f"git archive {spec} failed")
    return dest


def nix_eval(tree, body, raw=False):
    expr = f'let f = builtins.getFlake "path:{tree}"; in {body}'
    out = sh(NIX + ["eval", "--impure", "--raw" if raw else "--json", "--expr", expr])
    return out if raw else json.loads(out)


CONFIGURATIONS = {
    "nixos": ("nixosConfigurations", "config.system.build.toplevel"),
    "darwin": ("darwinConfigurations", "system"),
    "home": ("homeConfigurations", "activationPackage"),
}


def roots_of(tree, only, checks, pool, cache):
    """({root name: drv path}, source store path) of a tree, instantiating each root."""
    src = nix_eval(tree, "f.outPath", raw=True)
    key = hashlib.sha1(json.dumps([src, only, checks]).encode()).hexdigest()[:16]
    key = os.path.join(cache, f"roots-{key}.json")
    if os.path.exists(key):
        drvs = json.load(open(key))
        # the garbage collector may have taken them since
        if subprocess.run(NIX + ["path-info"] + sorted(set(drvs.values())), capture_output=True).returncode == 0:
            return drvs, src
    names = nix_eval(
        tree,
        "let n = builtins.attrNames; in {"
        + "".join(f"{k} = n (f.{o} or {{ }}); " for k, (o, _) in CONFIGURATIONS.items())
        + "pkg = builtins.mapAttrs (_: n) (f.packages or { });"
        + ("check = builtins.mapAttrs (_: n) (f.checks or { }); }" if checks else "check = { }; }"),
    )
    # one evaluation per configuration, and one per system for its packages and light checks
    batches = []
    for k, (output, path) in CONFIGURATIONS.items():
        batches += [{f"{k}-{n}": f'f.{output}."{n}".{path}.drvPath'} for n in names[k]]
    for k, output in (("pkg", "packages"), ("check", "checks")):
        for system, ns in names[k].items():
            todo = {f"{k}-{system}-{n}": f'f.{output}.{system}."{n}".drvPath' for n in ns}
            heavy = [r for r, n in zip(todo, ns) if k == "check" and re.match("nixos-|darwin-|home-|vm-", n)]
            batches += [{r: todo.pop(r)} for r in heavy] + [todo]
    batches = [{r: e for r, e in b.items() if re.search(only, r)} for b in batches]

    def evaluate(b):
        return nix_eval(tree, "{ " + " ".join(f"{json.dumps(r)} = {e};" for r, e in b.items()) + " }")

    drvs = {}
    for r in pool.map(evaluate, sorted((b for b in batches if b), key=len, reverse=True)):
        drvs.update(r)
    json.dump(drvs, open(key, "w"))
    return drvs, src


def closure(drvs):
    """{basename: derivation} for the closure of the given derivations."""
    if not drvs:
        return {}
    with tempfile.TemporaryFile("w+") as f:
        r = subprocess.run(NIX + ["derivation", "show", "-r"] + sorted(set(drvs)), stdout=f, stderr=subprocess.PIPE, text=True)
        if r.returncode != 0:
            die(f"nix derivation show failed\n{r.stderr[-3000:]}")
        f.seek(0)
        j = json.load(f)
    j = j.get("derivations", j)
    return {os.path.basename(k): v for k, v in j.items()}


def input_drvs(d):
    i = d.get("inputs", {}).get("drvs", d.get("inputDrvs", {}))
    return [os.path.basename(k) for k in i]


def out_hashes(d):
    """{output name: hash part of its path} for the outputs that have a path."""
    res = {}
    for name, o in d.get("outputs", {}).items():
        m = HASH.search(o.get("path") or "") if isinstance(o, dict) else None
        if m:
            res[name] = m.group(0)
    return res


def own_text(d, drvs, other):
    """(the derivation as text with each input that is not in `other` reduced to its name, {token: input})."""
    where = json.dumps({k: v for k, v in d.items() if k not in ("inputs", "inputDrvs")})

    def first_use(i):
        found = [where.find(h) for h in out_hashes(drvs[i]).values()]
        return (min((f for f in found if f >= 0), default=len(where)), i)

    sub = {h: f"<SELF.{name}>" for name, h in out_hashes(d).items()}
    tokens, seen = {}, collections.Counter()
    for i in sorted((i for i in input_drvs(d) if i not in other), key=first_use):
        name = drvs[i]["name"]
        token = f"{name}#{seen[name]}"  # inputs of one name are told apart by the order they are used in
        seen[name] += 1
        tokens[token] = i
        sub[i[:32]] = f"<DRV.{token}>"
        for out, h in out_hashes(drvs[i]).items():
            sub[h] = f"<OUT.{token}.{out}>"
    obj = json.loads(HASH.sub(lambda m: sub.get(m.group(0), m.group(0)), json.dumps(d)))
    for holder, field in ((obj.get("inputs", {}), "srcs"), (obj, "inputSrcs")):
        if isinstance(holder.get(field), list):
            holder[field] = sorted(holder[field])  # sorted by hash in the original
    return json.dumps(obj, sort_keys=True, indent=1), tokens


def changed_in_themselves(pairs, da, db):
    """[(name, text in A or None, text in B or None)] over the (A, B) root derivations `pairs`."""
    res, seen, todo = [], set(), list(pairs)
    while todo:
        ka, kb = pair = todo.pop()
        if ka == kb or pair in seen:
            continue
        seen.add(pair)
        (ta, ia), (tb, ib) = own_text(da[ka], da, db), own_text(db[kb], db, da)
        if ta != tb:
            res.append((db[kb]["name"], ta, tb))
        todo += [(ia[t], ib[t]) for t in ia.keys() & ib.keys()]
        res += [(da[ia[t]]["name"], own_text(da[ia[t]], da, db)[0], None) for t in ia.keys() - ib.keys()]
        res += [(db[ib[t]]["name"], None, own_text(db[ib[t]], db, da)[0]) for t in ib.keys() - ia.keys()]
    # what has a counterpart first
    return sorted(set(res), key=lambda c: (c[1] is None or c[2] is None, c[0], c[1] or "", c[2] or ""))


def read_expected(path):
    lines = (line.split("#")[0].strip() for line in open(path)) if path else []
    return [line for line in lines if line]


def main():
    ap = argparse.ArgumentParser(prog="fleet-diff", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("a")
    ap.add_argument("b")
    ap.add_argument("--checks", action="store_true", help="compare checks.<system>.* as well")
    ap.add_argument("--only", default=".", help="regex over root names")
    ap.add_argument("--expect", metavar="FILE", help="derivation names allowed to differ")
    ap.add_argument("--allow-missing", metavar="NAME", action="append", default=[], help="a root allowed to be in one tree only")
    ap.add_argument("--jobs", type=int, default=6, help="evaluations at once, about 2.5 GB each")
    ap.add_argument("--cache", default=os.path.join(tempfile.gettempdir(), "fleet-diff"))
    ap.add_argument("--show", type=int, default=5, help="changed derivations to print in full")
    a = ap.parse_args()
    expected = read_expected(a.expect)
    os.makedirs(a.cache, exist_ok=True)
    work = os.path.realpath(tempfile.mkdtemp(prefix="trees-", dir=a.cache))
    t0 = time.time()
    try:
        ta, tb = export(a.a, os.path.join(work, "a")), export(a.b, os.path.join(work, "b"))
        with cf.ThreadPoolExecutor(a.jobs) as pool, cf.ThreadPoolExecutor(2) as trees:
            (ra, sa), (rb, sb) = trees.map(lambda t: roots_of(t, a.only, a.checks, pool, a.cache), (ta, tb))
    finally:
        shutil.rmtree(work, ignore_errors=True)
    t1 = time.time()
    both = sorted(set(ra) & set(rb))
    if not both:
        die("no root is in both trees")
    differ = [r for r in both if ra[r] != rb[r]]
    with cf.ThreadPoolExecutor(2) as ex:
        da, db = ex.map(closure, ([ra[r] for r in differ], [rb[r] for r in differ]))
    missing = sorted(set(ra) ^ set(rb))
    not_allowed = [r for r in missing if not any(fnmatch.fnmatchcase(r, p) for p in a.allow_missing)]
    changed = changed_in_themselves([(os.path.basename(ra[r]), os.path.basename(rb[r])) for r in differ], da, db)
    unexpected = [c for c in changed if not any(fnmatch.fnmatchcase(c[0], p) for p in expected)]

    print(f"A {a.a}  source {sa}\nB {a.b}  source {sb}")
    print(f"roots {len(both)}  DIFFERENT {len(differ)}")
    print(f"evaluation {t1 - t0:.0f} s  comparison {time.time() - t1:.0f} s")
    for r in missing:
        print(f"ONLY IN {'A' if r in ra else 'B'}  {r}{'' if r in not_allowed else '  (allowed)'}")
    for r in differ:
        print(f"DIFFERENT  {r}")

    if differ:
        print(f"\nchanged in themselves: {len(changed)} derivation(s), {len(unexpected)} not expected")
        for c in changed:
            mark = " " if c in unexpected else "expected"
            print(f"  {mark:8} {c[0]}{'  (only in B)' if c[1] is None else '  (only in A)' if c[2] is None else ''}")
        for name, old, new in unexpected[: a.show] + [c for c in changed if c not in unexpected]:
            if old is not None and new is not None:
                print(f"\n--- {name}")
                diff = difflib.unified_diff(old.splitlines(), new.splitlines(), "A", "B", lineterm="", n=1)
                for line in list(diff)[:60]:
                    print(line[:400])
    names = {c[0] for c in changed}
    for p in expected:
        if not fnmatch.filter(names, p):
            print(f"expected, but did not change: {p}")

    ok = not not_allowed and (not differ or (changed and not unexpected))
    print(f"\n{'OK' if ok else 'NOT EQUAL'}: {len(both) - len(differ)} of {len(both)} roots equal"
          + (f", {len(not_allowed)} missing" if not_allowed else ""))
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
