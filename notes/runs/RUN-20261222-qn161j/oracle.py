#!/usr/bin/env python3
"""Compare every system and home of two trees of this flake, derivation by derivation.

    oracle.py A B [--only REGEX] [--jobs N] [--cache DIR] [--show N]

A and B are each a git revision, a directory holding an exported tree, or WORKTREE (the
tracked files of the working tree as they are on disk, uncommitted edits included; a new
file must be known to git, `git add -N`).

Each tree is evaluated as a `path:` flake, so it has no `rev`. The roots are
`nixosConfigurations.*.config.system.build.toplevel`, `darwinConfigurations.*.system` and
`homeConfigurations.*.activationPackage`; nothing is built. A root is EQUAL when its
derivation is the same in both trees after each derivation that differs has had three
things replaced by tokens: the tree's own source path, the derivation's own output paths,
and the derivation and output paths of those of its inputs that differ too (an input
stands for its rewritten content, bottom-up). What is left is what the build would see.

Exit status: 0 when every root present in both trees is EQUAL, 1 otherwise.
"""
import argparse
import concurrent.futures as cf
import difflib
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


def sh(args, **kw):
    r = subprocess.run(args, capture_output=True, text=True, **kw)
    if r.returncode != 0:
        sys.exit(f"failed: {' '.join(args)[:300]}\n{r.stderr[-3000:]}")
    return r.stdout


def export(spec, dest, repo):
    """A directory holding the tree `spec` names."""
    if os.path.isdir(spec):
        return os.path.abspath(spec)
    os.makedirs(dest)
    if spec == "WORKTREE":
        for f in sh(["git", "-C", repo, "ls-files", "-z"]).split("\0"):
            src = os.path.join(repo, f)
            if not f or not os.path.lexists(src):
                continue  # deleted in the working tree
            dst = os.path.join(dest, f)
            os.makedirs(os.path.dirname(dst), exist_ok=True)
            shutil.copy2(src, dst, follow_symlinks=False)
    else:
        rev = sh(["git", "-C", repo, "rev-parse", "--verify", spec + "^{commit}"]).strip()
        tar = subprocess.Popen(["git", "-C", repo, "archive", rev], stdout=subprocess.PIPE)
        subprocess.run(["tar", "-x", "-C", dest], stdin=tar.stdout, check=True)
        if tar.wait() != 0:
            sys.exit(f"git archive {spec} failed")
    return dest


def nix_eval(tree, body, raw=False):
    expr = f'let f = builtins.getFlake "path:{tree}"; in {body}'
    out = sh(NIX + ["eval", "--impure", "--raw" if raw else "--json", "--expr", expr])
    return out if raw else json.loads(out)


def roots_of(tree, only, jobs, cache):
    """({root name: drv path}, source store path) of a tree, instantiating each root."""
    src = nix_eval(tree, "f.outPath", raw=True)
    key = os.path.join(cache, f"roots-{os.path.basename(src)}-{hashlib.sha1(only.encode()).hexdigest()[:8]}.json")
    if os.path.exists(key):
        return json.load(open(key)), src
    names = nix_eval(
        tree,
        "{ nixos = builtins.attrNames f.nixosConfigurations;"
        " darwin = builtins.attrNames f.darwinConfigurations;"
        " home = builtins.attrNames f.homeConfigurations; }",
    )
    attr = {
        "nixos": 'f.nixosConfigurations."{}".config.system.build.toplevel.drvPath',
        "darwin": 'f.darwinConfigurations."{}".system.drvPath',
        "home": 'f.homeConfigurations."{}".activationPackage.drvPath',
    }
    todo = {f"{k}-{n}": attr[k].format(n) for k in attr for n in names[k]}
    todo = {r: e for r, e in todo.items() if re.search(only, r)}
    with cf.ThreadPoolExecutor(jobs) as ex:
        drvs = dict(zip(todo, ex.map(lambda e: nix_eval(tree, e, raw=True), todo.values())))
    json.dump(drvs, open(key, "w"))
    return drvs, src


def closure(drvs):
    """{basename: derivation} for the closure of the given derivations."""
    with tempfile.TemporaryFile("w+") as f:
        r = subprocess.run(NIX + ["derivation", "show", "-r"] + sorted(set(drvs)), stdout=f, stderr=subprocess.PIPE, text=True)
        if r.returncode != 0:
            sys.exit(f"nix derivation show failed\n{r.stderr[-3000:]}")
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


def canonicalise(drvs, common, src):
    """{basename: (digest, canonical text)} for every derivation not in `common`."""
    srch = HASH.search(src).group(0)
    canon = {}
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
        d = drvs[k]
        sub = {srch: "<SRC>"}
        for name, h in out_hashes(d).items():
            sub[h] = f"<SELF.{name}>"
        for i in input_drvs(d):
            if i in common:
                continue
            c = canon[i][0]
            sub[i[:32]] = f"<DRV.{c}>"
            for name, h in out_hashes(drvs[i]).items():
                sub[h] = f"<OUT.{c}.{name}>"
        text = HASH.sub(lambda m: sub.get(m.group(0), m.group(0)), json.dumps(d))
        obj = json.loads(text)
        for holder, field in ((obj.get("inputs", {}), "srcs"), (obj, "inputSrcs")):
            if isinstance(holder.get(field), list):
                holder[field] = sorted(holder[field])  # sorted by hash in the original
        text = json.dumps(obj, sort_keys=True, indent=1)
        canon[k] = (hashlib.sha256(text.encode()).hexdigest()[:20], text)
    return canon


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("a")
    ap.add_argument("b")
    ap.add_argument("--only", default=".", help="regex over root names (nixos-<host>, darwin-<host>, home-<user>@<host>)")
    ap.add_argument("--jobs", type=int, default=3, help="roots evaluated at once")
    ap.add_argument("--cache", default=os.path.join(tempfile.gettempdir(), "neusis-oracle"))
    ap.add_argument("--show", type=int, default=5, help="differing derivations to print")
    a = ap.parse_args()
    repo = sh(["git", "rev-parse", "--show-toplevel"]).strip()
    os.makedirs(a.cache, exist_ok=True)
    work = tempfile.mkdtemp(prefix="trees-", dir=a.cache)
    t0 = time.time()
    try:
        ta, tb = export(a.a, os.path.join(work, "a"), repo), export(a.b, os.path.join(work, "b"), repo)
        ra, sa = roots_of(ta, a.only, a.jobs, a.cache)
        rb, sb = roots_of(tb, a.only, a.jobs, a.cache)
    finally:
        shutil.rmtree(work, ignore_errors=True)
    t1 = time.time()
    both = sorted(set(ra) & set(rb))
    da, db = closure([ra[r] for r in both]), closure([rb[r] for r in both])
    common = set(da) & set(db)
    ca, cb = canonicalise(da, common, sa), canonicalise(db, common, sb)

    def digest(c, drv):
        k = os.path.basename(drv)
        return k if k in common else c[k][0]

    differ = [r for r in both if digest(ca, ra[r]) != digest(cb, rb[r])]
    moved = [r for r in both if ra[r] != rb[r]]
    carry = sorted({d["name"] for d in db.values() if os.path.basename(sb) in d.get("inputs", {}).get("srcs", d.get("inputSrcs", []))})

    print(f"A {a.a}  source {sa}\nB {a.b}  source {sb}")
    print(f"roots {len(both)}  drvPath differs {len(moved)}  DIFFERENT after rewrite {len(differ)}")
    print(f"derivations: A {len(da)}  B {len(db)}  not shared {len(ca)} / {len(cb)}")
    print(f"evaluation {t1 - t0:.0f} s  comparison {time.time() - t1:.0f} s")
    for r in sorted(set(ra) ^ set(rb)):
        print(f"ONLY IN {'A' if r in ra else 'B'}  {r}")
    for r in both:
        print(f"{'DIFFERENT' if r in differ else 'EQUAL    '}  {r}")
    print(f"derivations of B that take the source path as an input ({len(carry)}): {', '.join(carry[:40])}{' ...' if len(carry) > 40 else ''}")

    if differ:
        # where the difference starts: a derivation of B with no equal in A whose differing inputs all have one
        in_a = {c[0] for c in ca.values()}
        origins = [
            k
            for k, (c, _) in cb.items()
            if c not in in_a and all(i in common or cb[i][0] in in_a for i in input_drvs(db[k]))
        ]
        by_name = {}
        for k in ca:
            by_name.setdefault(da[k]["name"], []).append(k)
        print(f"\nthe difference starts in {len(origins)} derivation(s) of B:")
        for k in sorted(origins, key=lambda k: db[k]["name"])[: a.show]:
            name = db[k]["name"]
            olds = by_name.get(name, [])
            print(f"\n--- {name} ({'no derivation of that name in A' if not olds else 'against A'})")
            if olds:
                diff = difflib.unified_diff(ca[olds[0]][1].splitlines(), cb[k][1].splitlines(), "A", "B", lineterm="", n=1)
                for line in list(diff)[:60]:
                    print(line[:400])
    sys.exit(1 if differ else 0)


if __name__ == "__main__":
    main()
