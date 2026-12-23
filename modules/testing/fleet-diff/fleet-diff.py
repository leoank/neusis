# flake8: noqa
"""Compare every system, home and package of two trees of a fleet's flake.

    neusis machine diff A B [--checks] [--only REGEX] [--expect FILE] [--allow-missing NAME]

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

A derivation is REORDERED when nothing in it changed but the order of a list whose order can be
shown not to matter: the packages of a `buildEnv` when no two that changed places supply the
same file (they are built or fetched to look), and the settings of a `nix.conf` that are sets.
The module system merges lists in import order, so moving an import reorders them.
--allow-reorder accepts these; each is printed.

Exit status: 0 when every root is in both trees and EQUAL, or differs only by derivations
--expect names or --allow-reorder accepts; 1 otherwise; 2 when the comparison could not be made.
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


def nix_eval(tree, body, raw=False, write=True):
    """Evaluate `body` with the tree's flake as `f`. Without `write` the derivations are not put in the store,
    which takes most of the time; an evaluation that has to build something first is made again with it."""
    expr = f'let f = builtins.getFlake "path:{tree}"; in {body}'
    args = ["--impure", "--raw" if raw else "--json", "--expr", expr]
    if not write:
        r = subprocess.run(NIX + ["eval", "--read-only"] + args, capture_output=True, text=True)
        if r.returncode == 0:
            return r.stdout if raw else json.loads(r.stdout)
    out = sh(NIX + ["eval"] + args)
    return out if raw else json.loads(out)


SYSTEMS = ["x86_64-linux", "aarch64-linux", "aarch64-darwin", "x86_64-darwin"]
CONFIGURATIONS = {
    "nixos": ("nixosConfigurations", "config.system.build.toplevel"),
    "darwin": ("darwinConfigurations", "system"),
    "home": ("homeConfigurations", "activationPackage"),
}


def write_roots(tree, roots, pool):
    """Put these roots' derivations in the store, to read them."""
    attrs = {}
    for r in roots:
        kind, name = r.split("-", 1)
        if kind in CONFIGURATIONS:
            attrs[r] = f'f.{CONFIGURATIONS[kind][0]}."{name}".{CONFIGURATIONS[kind][1]}'
        else:
            system = next(s for s in SYSTEMS if name.startswith(s + "-"))
            attrs[r] = f'f.{"packages" if kind == "pkg" else "checks"}.{system}."{name[len(system) + 1:]}"'
    list(pool.map(lambda a: nix_eval(tree, f"{a}.drvPath", raw=True), attrs.values()))


def roots_of(tree, only, checks, pool, cache):
    """({root name: drv path}, source store path) of a tree; nothing is written to the store."""
    src = nix_eval(tree, "f.outPath", raw=True)
    key = hashlib.sha1(json.dumps([src, only, checks]).encode()).hexdigest()[:16]
    key = os.path.join(cache, f"roots-{key}.json")
    if os.path.exists(key):
        return json.load(open(key)), src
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
        return nix_eval(tree, "{ " + " ".join(f"{json.dumps(r)} = {e};" for r, e in b.items()) + " }", write=False)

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
    """[(name, text in A or None, text in B or None, derivation in B or None)] over the (A, B) root derivations `pairs`."""
    res, seen, todo = [], set(), list(pairs)
    while todo:
        ka, kb = pair = todo.pop()
        if ka == kb or pair in seen:
            continue
        seen.add(pair)
        (ta, ia), (tb, ib) = own_text(da[ka], da, db), own_text(db[kb], db, da)
        if ta != tb:
            res.append((db[kb]["name"], ta, tb, kb))
        todo += [(ia[t], ib[t]) for t in ia.keys() & ib.keys()]
        res += [(da[ia[t]]["name"], own_text(da[ia[t]], da, db)[0], None, None) for t in ia.keys() - ib.keys()]
        res += [(db[ib[t]]["name"], None, own_text(db[ib[t]], db, da)[0], ib[t]) for t in ib.keys() - ia.keys()]
    # what has a counterpart first
    return sorted(set(res), key=lambda c: (c[1] is None or c[2] is None, c[0], c[1] or "", c[2] or "", c[3] or ""))


NIX_CONF_SETS = {"allowed-users", "experimental-features", "system-features", "trusted-public-keys", "trusted-users"}


def without_order(d):
    """A derivation with the lists whose order may not matter sorted: a buildEnv's packages and links, nix.conf's sets."""
    d = json.loads(json.dumps(d))
    attrs = d.get("structuredAttrs") or {}
    if "chosenOutputs" in attrs and "pathsToLink" in attrs:
        attrs["chosenOutputs"].sort(key=json.dumps)
        attrs["pathsToLink"].sort()
    if d["name"] == "nix.conf":
        for holder in (attrs, d["env"]):
            if "text" in holder:
                lines = [line.partition(" = ") for line in holder["text"].split("\n")]
                holder["text"] = "\n".join(k + eq + (" ".join(sorted(v.split())) if k in NIX_CONF_SETS else v) for k, eq, v in lines)
    return d


# what a buildEnv leaves out whatever it links (nixpkgs pkgs/build-support/buildenv/builder.pl)
LEFT_OUT = re.compile(r"/propagated-build-inputs(/|$)|/nix-support(/|$)|.*info/dir$|/share/mime/(?!packages)|(.*/)?(perllocal\.pod|log)(/|$)")


def files_of(path, links):
    """The files of a store path that a buildEnv linking `links` would take."""
    res = set()
    for top, dirs, files in os.walk(path):
        for f in files + [x for x in dirs if os.path.islink(os.path.join(top, x))]:
            rel = os.path.join(top, f)[len(path):]
            if LEFT_OUT.match(rel):
                continue
            if "/" in links or any(rel == link or rel.startswith(link + "/") for link in links):
                res.add(rel)
    return res


def reorder_problem(old, new, raw):
    """None when the derivations (as text) differ only by an order that does not matter, else why not.

    `raw` is the new derivation as it is, with its real paths."""
    old, new = json.loads(old), json.loads(new)
    if without_order(old) != without_order(new):
        return "not only order changed"
    attrs = new.get("structuredAttrs") or {}
    if "chosenOutputs" not in attrs:
        return None

    def first_places(chosen):  # a package listed twice counts where it is first
        res = {}
        for i, c in enumerate(chosen):
            res.setdefault(json.dumps(c), i)
        return res

    before, after = first_places(old["structuredAttrs"]["chosenOutputs"]), first_places(attrs["chosenOutputs"])
    order = sorted(after, key=after.get)
    swapped = [(after[x], after[y]) for i, x in enumerate(order) for y in order[i + 1:] if before[x] > before[y]]
    packages = raw["structuredAttrs"]["chosenOutputs"]
    need = {i for pair in swapped for i in pair}
    paths = sorted({p for i in need for p in packages[i]["paths"]})
    root = os.environ.get("FLEET_DIFF_STORE_ROOT", "")
    missing = [p for p in paths if not os.path.exists(root + p)]
    if missing:
        outs = json.loads(sh(NIX + ["derivation", "show"] + ["/nix/store/" + d for d in input_drvs(raw)]))
        outs = outs.get("derivations", outs)
        by_out = {h: k for k, v in outs.items() for h in out_hashes(v).values()}
        wanted = sorted({"/nix/store/" + os.path.basename(by_out[HASH.search(p).group(0)]) + "^*" for p in missing})
        r = subprocess.run(NIX + ["build", "--no-link"] + wanted, capture_output=True, text=True)
        if r.returncode != 0:
            return f"could not build what changed places: {r.stderr[-400:]}"
    links = attrs["pathsToLink"]
    for i in need:
        for p in packages[i]["paths"]:
            if os.path.exists(root + p + "/nix-support/propagated-user-env-packages"):
                return f"{p} changed places and brings other packages with it"
    files = {i: set().union(*(files_of(root + p, links) for p in packages[i]["paths"])) for i in need}
    for i, j in swapped:
        both = files[i] & files[j]
        if both and packages[i]["priority"] == packages[j]["priority"]:
            return f"{packages[i]['paths'][0]} and {packages[j]['paths'][0]} changed places and both have {sorted(both)[0]}"
    return None


def excerpts(old, new, around=80):
    """The lines that differ, a long one cut to what differs in it."""
    res = []
    for line in difflib.unified_diff(old.splitlines(), new.splitlines(), "A", "B", lineterm="", n=1):
        if len(line) > 400 and line[0] == "+" and res and res[-1][0] == "-" and len(res[-1]) > 400:
            a, b = res.pop()[1:], line[1:]
            start = len(os.path.commonprefix([a, b]))
            end = len(os.path.commonprefix([a[start:][::-1], b[start:][::-1]]))
            for sign, text in (("-", a), ("+", b)):
                res.append(f"{sign} …{text[max(0, start - around):len(text) - end + around][:600]}…")
        else:
            res.append(line)
    return [line[:700] for line in res]


def read_expected(path):
    lines = (line.split("#")[0].strip() for line in open(path)) if path else []
    return [line for line in lines if line]


def main():
    ap = argparse.ArgumentParser(prog="neusis machine diff", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("a")
    ap.add_argument("b")
    ap.add_argument("--checks", action="store_true", help="compare checks.<system>.* as well")
    ap.add_argument("--only", default=".", help="regex over root names")
    ap.add_argument("--expect", metavar="FILE", help="derivation names allowed to differ")
    ap.add_argument("--allow-reorder", action="store_true", help="accept a changed order that is shown not to matter")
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
        with cf.ThreadPoolExecutor(a.jobs) as pool, cf.ThreadPoolExecutor(min(2, a.jobs)) as trees:
            (ra, sa), (rb, sb) = trees.map(lambda t: roots_of(t, a.only, a.checks, pool, a.cache), (ta, tb))
            both = sorted(set(ra) & set(rb))
            differ = [r for r in both if ra[r] != rb[r]]
            list(trees.map(lambda t: write_roots(t, differ, pool), (ta, tb)))
    finally:
        shutil.rmtree(work, ignore_errors=True)
    t1 = time.time()
    if not both:
        die("no root is in both trees")
    with cf.ThreadPoolExecutor(2) as ex:
        da, db = ex.map(closure, ([ra[r] for r in differ], [rb[r] for r in differ]))
    missing = sorted(set(ra) ^ set(rb))
    not_allowed = [r for r in missing if not any(fnmatch.fnmatchcase(r, p) for p in a.allow_missing)]
    changed = changed_in_themselves([(os.path.basename(ra[r]), os.path.basename(rb[r])) for r in differ], da, db)
    verdicts = {}
    for c in changed:
        verdicts[c] = "expected" if any(fnmatch.fnmatchcase(c[0], p) for p in expected) else ""
        if a.allow_reorder and not verdicts[c] and c[1] and c[2]:
            why = reorder_problem(c[1], c[2], db[c[3]])
            verdicts[c] = "REORDERED" if why is None else ""
            if why and why != "not only order changed":
                print(f"{c[0]}: only the order changed, but {why}")
    unexpected = [c for c in changed if not verdicts[c]]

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
            print(f"  {verdicts[c]:9} {c[0]}{'  (only in B)' if c[1] is None else '  (only in A)' if c[2] is None else ''}")
        for name, old, new, _ in unexpected[: a.show] + [c for c in changed if verdicts[c] == "expected"]:
            if old is not None and new is not None:
                print(f"\n--- {name}")
                for line in excerpts(old, new)[:60]:
                    print(line)
    names = {c[0] for c in changed}
    for p in expected:
        if not fnmatch.filter(names, p):
            print(f"expected, but did not change: {p}")

    ok = not not_allowed and (not differ or (changed and not unexpected))
    print(f"\n{'OK' if ok else 'NOT EQUAL'}: {len(both) - len(differ)} of {len(both)} roots equal"
          + (f", {len(not_allowed)} missing" if not_allowed else "")
          + (f", {n} derivation(s) reordered" if (n := list(verdicts.values()).count("REORDERED")) else ""))
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
