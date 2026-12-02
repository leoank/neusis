"""Read `nix derivation show -r` JSON on stdin; print one line per fixed-output output:
`<mode> <hash> <name> <expected path>`, mode `flat` or `nar` (others are reported on stderr).

A fixed-output path depends only on the store dir, name, hashing mode and hash, so the same
content fetched into /nix/store from cache.nixos.org and added to another store with
`nix store add` lands at exactly the path the derivation expects there.
"""
import json
import sys

d = json.load(sys.stdin)
drvs = d.get("derivations", d)
for key, drv in drvs.items():
    for out, o in drv.get("outputs", {}).items():
        h = o.get("hash")
        if not h:
            continue
        mode = o.get("method", "flat")
        name = drv["name"] if out == "out" else f'{drv["name"]}-{out}'
        path = o.get("path") or drv.get("env", {}).get(out, "")
        if mode not in ("flat", "nar"):
            print(f"skip {key}: method {mode}", file=sys.stderr)
            continue
        print(mode, h, name, path)
