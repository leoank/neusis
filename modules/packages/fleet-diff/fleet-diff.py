# flake8: noqa
"""Compare every system, home and package of two trees of a fleet's flake.

    fleet-diff A B [--checks] [--only REGEX] [--expect FILE] [--allow-missing NAME]

A and B are each a git revision, a directory holding an exported tree, or WORKTREE (the
tracked files of the working tree as they are on disk, uncommitted edits included; a new
file under an import root must be known to git, `git add -N`, or WORKTREE is refused).

Each tree is evaluated as a `path:` flake, so it has no `rev`; nothing is built. The roots:

    nixos-<host>, darwin-<host>, home-<user>@<host>   the configurations
    pkg-<system>-<name>                               packages.<system>.<name>
    check-<system>-<name>                             checks.<system>.<name>, with --checks

A root is EQUAL when its derivation is the same in both trees after each derivation that
differs has had three things replaced by tokens: the tree's own source path, the
derivation's own output paths, and the derivation and output paths of those of its inputs
that differ too (an input stands for its rewritten content, bottom-up). What is left is
what the build would see.

For the roots that differ it prints the derivations that changed in themselves, not those
that only depend on one that did. --expect names the derivations allowed to be among them
(one shell pattern per line, `#` comments); --allow-missing names a root that may be in one
tree only (a shell pattern, repeatable).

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
IMPORT_ROOTS = ["modules", "fleet"]  # what import-tree reads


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
        new = sh(["git", "-C", repo, "ls-files", "-z", "--others", "--exclude-standard", "--"] + IMPORT_ROOTS)
        if new:
            die("WORKTREE: untracked files under an import root would be left out; `git add -N` them:\n  "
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


def rewrite(d, src, drvs, token):
    """The derivation as text, `token(input)` standing for each input that has one."""
    sub = {HASH.search(src).group(0): "<SRC>"}
    for name, h in out_hashes(d).items():
        sub[h] = f"<SELF.{name}>"
    for i in input_drvs(d):
        t = token(i)
        if t is None:
            continue
        sub[i[:32]] = f"<DRV.{t}>"
        for name, h in out_hashes(drvs[i]).items():
            sub[h] = f"<OUT.{t}.{name}>"
    obj = json.loads(HASH.sub(lambda m: sub.get(m.group(0), m.group(0)), json.dumps(d)))
    for holder, field in ((obj.get("inputs", {}), "srcs"), (obj, "inputSrcs")):
        if isinstance(holder.get(field), list):
            holder[field] = sorted(holder[field])  # sorted by hash in the original
    return json.dumps(obj, sort_keys=True, indent=1)


def digests(drvs, common, src):
    """{basename: digest of the rewritten derivation} for every derivation not in `common`."""
    digest = {}
    order, seen, stack = [], set(), [(k, False) for k in drvs if k not in common]
    while stack:  # post-order, iteratively: closures are deep
        k, done = stack.pop()
        if done:
            order.append(k)
            continue
        if k in seen:
            continue
        seen.add(k)
        stack.append((k, True))
        stack.extend((i, False) for i in input_drvs(drvs[k]) if i not in common and i not in seen)
    for k in order:
        text = rewrite(drvs[k], src, drvs, lambda i: None if i in common else digest[i])
        digest[k] = hashlib.sha256(text.encode()).hexdigest()[:20]
    return digest


def changed_in_themselves(da, db, ca, cb, sa, sb):
    """[(name, text in A or None, text in B)]: what differs with an input that differs reduced to its name."""

    def own_text(drvs, digest, other, src):
        shared = set(other.values())
        res = collections.defaultdict(list)
        for k, c in digest.items():
            if c in shared:
                continue

            def token(i):
                if i not in digest:
                    return None  # the same derivation in both trees
                return digest[i] if digest[i] in shared else "~" + drvs[i]["name"]

            res[drvs[k]["name"]].append(rewrite(drvs[k], src, drvs, token))
        return res

    ta, tb = own_text(da, ca, cb, sa), own_text(db, cb, ca, sb)
    res = []
    for name in sorted(tb):
        old = [t for t in ta.get(name, []) if t not in tb[name]]
        for t in tb[name]:
            if t not in ta.get(name, []):
                near = difflib.get_close_matches(t, old, 1, 0) if len(old) > 1 else old
                res.append((name, near[0] if near else None, t))
    return sorted(res, key=lambda c: (c[1] is None, c[0]))  # what has a counterpart first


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
    moved = [r for r in both if ra[r] != rb[r]]  # the same drvPath is the same derivation: no need to read those
    with cf.ThreadPoolExecutor(2) as ex:
        da, db = ex.map(closure, ([ra[r] for r in moved], [rb[r] for r in moved]))
    common = set(da) & set(db)
    ca, cb = digests(da, common, sa), digests(db, common, sb)

    def same(r):
        ka, kb = os.path.basename(ra[r]), os.path.basename(rb[r])
        return ca.get(ka, ka) == cb.get(kb, kb)

    differ = [r for r in moved if not same(r)]
    missing = sorted(set(ra) ^ set(rb))
    not_allowed = [r for r in missing if not any(fnmatch.fnmatchcase(r, p) for p in a.allow_missing)]
    changed = changed_in_themselves(da, db, ca, cb, sa, sb) if differ else []
    unexpected = [c for c in changed if not any(fnmatch.fnmatchcase(c[0], p) for p in expected)]

    print(f"A {a.a}  source {sa}\nB {a.b}  source {sb}")
    print(f"roots {len(both)}  drvPath differs {len(moved)}  DIFFERENT after rewrite {len(differ)}")
    if moved:
        print(f"derivations of those: A {len(da)}  B {len(db)}  not shared {len(ca)} / {len(cb)}")
    print(f"evaluation {t1 - t0:.0f} s  comparison {time.time() - t1:.0f} s")
    for r in missing:
        print(f"ONLY IN {'A' if r in ra else 'B'}  {r}{'' if r in not_allowed else '  (allowed)'}")
    for r in differ:
        print(f"DIFFERENT  {r}")

    if differ:
        print(f"\nchanged in themselves: {len(changed)} derivation(s), {len(unexpected)} not expected")
        for name, old, _ in changed:
            mark = " " if (name, old, _) in unexpected else "expected"
            print(f"  {mark:8} {name}{'  (new)' if old is None else ''}")
        for name, old, new in unexpected[: a.show]:
            print(f"\n--- {name}{'  (no derivation of that name in A)' if old is None else ''}")
            if old is not None:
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
