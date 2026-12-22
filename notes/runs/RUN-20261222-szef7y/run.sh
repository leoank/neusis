#!/usr/bin/env bash
# RUN-20261222-szef7y: which file defines each nix-unit group (from the module system), and
# how the time of a full run is spread over the test tree's directories. Eval only.
# Run from the repo root: nix develop -c notes/runs/RUN-20261222-szef7y/run.sh
set -uo pipefail
root=$(git rev-parse --show-toplevel)
out=${YAJNA_RUN_DIR:-$(cd "$(dirname "$0")" && pwd)}
work=$(mktemp -d "${TMPDIR:-/tmp}/harness-time.XXXXXX")
trap 'rm -rf "$work"' EXIT
flake="(builtins.getFlake \"git+file://$root\")"
sys=$(nix eval --impure --raw --expr builtins.currentSystem)
nixunit=$(nix build --no-link --print-out-paths --impure --expr "$flake.inputs.nixpkgs.legacyPackages.$sys.nix-unit")/bin/nix-unit

# 1. group -> defining file, read from the option's definitions inside the per-system module
nix eval --impure --json --expr "
  let
    f = $flake;
    probe = { flake-parts-lib, ... }: {
      options.perSystem = flake-parts-lib.mkPerSystemOption ({ options, lib, ... }: {
        options.testFiles = lib.mkOption {
          type = lib.types.raw;
          default = map (d: { file = toString d.file; groups = builtins.attrNames d.value; }) options.tests.definitionsWithLocations;
        };
      });
    };
    eval = f.inputs.flake-parts.lib.evalFlakeModule { inputs = f.inputs // { self = f; }; } {
      imports = [ (f.inputs.import-tree (f.outPath + \"/modules\")) probe ];
    };
  in eval.config.allSystems.$sys.testFiles" > "$work/files.json" 2> "$work/err" || { echo "locations: ERROR $(grep -m1 -A3 error: "$work/err" | tr '\n' ' ' | cut -c1-400)" | tee "$out/result.txt"; exit 0; }

WORK=$work NIXUNIT=$nixunit FLAKE="git+file://$root" SYS=$sys python3 - <<'PY' | tee "$out/result.txt"
import collections, json, os, re, subprocess, time
w = os.environ["WORK"]
defs = json.load(open(f"{w}/files.json"))
group_file = {}
for d in defs:
    rel = re.sub(r"^/nix/store/[^/]+/", "", d["file"])
    rel = rel.split(", via option")[0]
    for g in d["groups"]:
        group_file.setdefault(g, []).append(rel)
known = {g: fs for g, fs in group_file.items() if all(f.endswith(".nix") and "tests/" in f for f in fs)}
print(f"groups {len(group_file)}  with a defining file under modules/tests {len(known)}  defined in more than one file {sum(len(set(v)) > 1 for v in group_file.values())}")
for g, fs in list(group_file.items())[:4]:
    print(f"  {g:32s} {fs[0]}")
odd = {g: fs for g, fs in group_file.items() if g not in known}
for g, fs in list(odd.items())[:5]:
    print(f"  NOT UNDER tests/: {g} {fs}")

buckets = collections.defaultdict(list)
for g, fs in group_file.items():
    parts = fs[0].split("/")
    i = parts.index("tests") if "tests" in parts else 0
    buckets[parts[i + 1] if len(parts) > i + 2 else "(root)"].append(g)

def run(groups):
    names = " ".join(json.dumps(g) for g in groups)
    expr = f'let t = (builtins.getFlake "{os.environ["FLAKE"]}").tests.{os.environ["SYS"]}; in builtins.listToAttrs (map (g: {{ name = g; value = t.${{g}}; }}) [ {names} ])'
    s = time.time()
    p = subprocess.run([os.environ["NIXUNIT"], "--impure", "--expr", expr], capture_output=True, text=True)
    m = re.search(r"(\d+)/(\d+) successful", p.stdout + p.stderr)
    return time.time() - s, (m.group(0) if m else "no summary: " + (p.stderr.strip().splitlines() or ["?"])[-1][:80])

print(f"\n{'bucket':18s} {'groups':>6s} {'seconds':>8s}  result")
t, r = run(["harness"])
print(f"{'harness alone':18s} {1:6d} {t:8.1f}  {r}")
floor = t
total = 0.0
for b in sorted(buckets, key=lambda b: -len(buckets[b])):
    t, r = run(buckets[b])
    total += t
    print(f"{b:18s} {len(buckets[b]):6d} {t:8.1f}  {r}")
print(f"{'sum of buckets':18s} {sum(map(len, buckets.values())):6d} {total:8.1f}")
t, r = run(sorted(group_file))
print(f"{'all, one process':18s} {len(group_file):6d} {t:8.1f}  {r}")
PY
