#!/usr/bin/env python3
"""Prune a Nix file binary cache (file://) without breaking what stays in it.

Nix has no garbage collector for binary caches. Deleting a narinfo whose path another cached
path refers to makes consumers rebuild that other path too, while `nix build --dry-run` still
promises a fetch (EXP-20261202-rabxdn, H3). So this works on closures:

* A path's *effective age* is the age of the newest narinfo among the path itself and every
  cached path that depends on it (its reverse closure). A path stays while anything pushed
  recently needs it, and goes once nothing does. A deleted path's dependents are never younger,
  so they go with it: the cache stays closed under references.
* Any narinfo that refers to a path the cache lacks is deleted too (repeat until none), which
  also repairs damage from pruning by hand.
* A NAR file no remaining narinfo names is deleted only when it is older than --nar-grace
  hours: a push writes the NAR before its narinfo.

Age is the narinfo's mtime: the time of its first push, unless the pusher touches the closure's
narinfos after `nix copy` (docs/lmb/compute.md shows how). Dry run unless --apply.
Python 3.6+, standard library only (runs on the sparks and on AlmaLinux hosts).
"""
import argparse
import os
import sys
import time


def read_narinfos(cache):
    infos = {}
    for name in os.listdir(cache):
        if not name.endswith(".narinfo"):
            continue
        path = os.path.join(cache, name)
        fields = {}
        try:
            with open(path) as f:
                for line in f:
                    k, _, v = line.rstrip("\n").partition(": ")
                    fields[k] = v
            mtime = os.stat(path).st_mtime
        except FileNotFoundError:  # deleted under us
            continue
        h = name[: -len(".narinfo")]
        refs = {r[:32] for r in fields.get("References", "").split() if r}
        refs.discard(h)
        infos[h] = {"file": path, "url": fields.get("URL", ""), "refs": refs,
                    "mtime": mtime, "store_path": fields.get("StorePath", h)}
    return infos


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("cache", help="the cache directory (what follows file:// in its URL)")
    ap.add_argument("--older-than", type=float, required=True, metavar="DAYS",
                    help="delete paths whose effective age exceeds this")
    ap.add_argument("--nar-grace", type=float, default=24, metavar="HOURS",
                    help="keep unnamed NAR files younger than this (default 24)")
    ap.add_argument("--apply", action="store_true", help="delete; without it, only report")
    ap.add_argument("--now", type=float, default=None, help=argparse.SUPPRESS)  # tests
    a = ap.parse_args()

    cache = a.cache.rstrip("/")
    if not os.path.isfile(os.path.join(cache, "nix-cache-info")):
        sys.exit(f"{cache}: no nix-cache-info, not a binary cache")
    now = a.now if a.now is not None else time.time()
    infos = read_narinfos(cache)

    # reverse references: who depends on h
    dependents = {h: set() for h in infos}
    for h, i in infos.items():
        for r in i["refs"]:
            if r in dependents:
                dependents[r].add(h)

    # effective mtime: newest over the reverse closure (iterate to a fixed point)
    eff = {h: i["mtime"] for h, i in infos.items()}
    changed = True
    while changed:
        changed = False
        for h in infos:
            m = max([eff[h]] + [eff[d] for d in dependents[h]])
            if m > eff[h]:
                eff[h], changed = m, True

    cutoff = now - a.older_than * 86400
    doomed = {h for h in infos if eff[h] < cutoff}
    # dangling references: delete what refers to anything absent, until stable
    while True:
        keep = set(infos) - doomed
        broken = {h for h in keep if any(r not in keep for r in infos[h]["refs"])}
        if not broken:
            break
        doomed |= broken
    keep = set(infos) - doomed

    named = {os.path.basename(infos[h]["url"]) for h in keep if infos[h]["url"]}
    nar_dir = os.path.join(cache, "nar")
    nar_doomed, nar_young, nar_bytes = [], 0, 0
    if os.path.isdir(nar_dir):
        for n in os.listdir(nar_dir):
            if n in named:
                continue
            p = os.path.join(nar_dir, n)
            st = os.stat(p)
            if now - st.st_mtime < a.nar_grace * 3600:
                nar_young += 1
                continue
            nar_doomed.append(p)
            nar_bytes += st.st_size

    print(f"narinfos: {len(infos)}, delete {len(doomed)}, keep {len(keep)}")
    print(f"NAR files to delete: {len(nar_doomed)} ({nar_bytes / 1e6:.1f} MB); "
          f"unnamed but younger than {a.nar_grace:g} h, kept: {nar_young}")
    for h in sorted(doomed, key=lambda h: infos[h]["store_path"]):
        print(f"  - {infos[h]['store_path']} (effective age {(now - eff[h]) / 86400:.1f} d)")
    if not a.apply:
        print("dry run: nothing deleted (--apply to delete)")
        return
    # narinfos first, so no consumer sees a narinfo whose NAR is already gone
    for h in doomed:
        try:
            os.remove(infos[h]["file"])
        except FileNotFoundError:
            pass
    for p in nar_doomed:
        try:
            os.remove(p)
        except FileNotFoundError:
            pass
    print("deleted")


if __name__ == "__main__":
    main()
