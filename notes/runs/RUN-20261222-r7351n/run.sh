#!/usr/bin/env bash
# RUN-20261222-r7351n: is importing every neusis module (and the upstream modules they sit on)
# into a bare fixture machine or home without effect on its derivation? Eval only.
# Run from the repo root: nix develop -c notes/runs/RUN-20261222-r7351n/run.sh
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=${YAJNA_RUN_DIR:-$(cd "$(dirname "$0")" && pwd)}
ROOT=$root python3 - <<'PY' | tee "$out/result.txt"
import concurrent.futures as cf, json, os, subprocess

root = os.environ["ROOT"]
PRE = f'''let
  f = builtins.getFlake "git+file://{root}";
  t = f.neusis.lib.tests;
  i = f.inputs;
  pkgs = import i.nixpkgs {{ system = "aarch64-darwin"; overlays = builtins.attrValues f.overlays; config.allowUnfree = true; }};
  up = {{
    nixos = {{ home-manager = i.home-manager.nixosModules.home-manager; agenix = i.agenix.nixosModules.default;
              agenix-rekey = i.agenix-rekey.nixosModules.default; comin = i.comin.nixosModules.comin; }};
    darwin = {{ home-manager = i.home-manager.darwinModules.home-manager; agenix = i.agenix.darwinModules.default;
               agenix-rekey = i.agenix-rekey.darwinModules.default; comin = i.comin.darwinModules.comin; }};
    hm = {{ }};
  }};
  # agenix-rekey asserts a master identity as soon as it is imported; the reference set gives it one
  sat = {{ age.rekey.masterIdentities = [ {{ identity = "/nonexistent"; pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFH40XzfXPtcTwJ8FHxHXCaEteylFOwtuw5TaY5CZ5NS"; }} ]; }};
  ref = c: if c == "hm" then [ ] else builtins.attrValues up.${{c}} ++ [ sat ];
  sub = n: builtins.match "(supercharged-git|supercharged-shell|terminal-velocity)-.+" n != null;
  own = {{ nixos = f.nixosModules; darwin = f.darwinModules; hm = f.homeModules; }};
  root = {{
    nixos = ms: (t.evalNixos {{ modules = ms; }}).system.build.toplevel.drvPath;
    darwin = ms: (t.evalDarwin {{ modules = ms; }}).system.build.toplevel.drvPath;
    hm = ms: (t.evalHm {{ inherit pkgs; modules = ms; }}).home.activationPackage.drvPath;
  }};
in '''

def ev(body, raw=True):
    r = subprocess.run(["nix", "eval", "--impure", "--raw" if raw else "--json", "--expr", PRE + body], capture_output=True, text=True)
    if r.returncode == 0:
        return r.stdout
    lines = [l.strip() for l in r.stderr.splitlines() if l.strip()]
    at = max((n for n, l in enumerate(lines) if l.startswith("error:")), default=0)
    return "ERROR " + " ".join(lines[at : at + 3])[:300]

names = json.loads(ev("{ nixos = builtins.attrNames own.nixos; darwin = builtins.attrNames own.darwin; hm = builtins.attrNames own.hm; up = builtins.attrNames up.nixos; }", raw=False))
jobs = {}
for c in ("nixos", "darwin", "hm"):
    ups = names["up"] if c != "hm" else []
    jobs[(c, "bare")] = f"root.{c} [ ]"
    jobs[(c, "upstream")] = f'root.{c} (ref "{c}")'
    jobs[(c, "all")] = f'root.{c} (ref "{c}" ++ builtins.attrValues own.{c})'
    if c == "hm":  # the umbrellas without their separately exported tools, and without secrets
        jobs[(c, "all-but")] = f'root.{c} (builtins.attrValues (pkgs.lib.filterAttrs (n: _: !(sub n) && n != "secrets") own.{c}))'
    for u in ups:
        jobs[(c, "up:" + u)] = f'root.{c} [ up.{c}."{u}" ]'
    for n in names[c]:
        jobs[(c, n)] = f'root.{c} (ref "{c}" ++ [ own.{c}."{n}" ])'
with cf.ThreadPoolExecutor(6) as ex:
    res = dict(zip(jobs, ex.map(ev, jobs.values())))

for c in ("nixos", "darwin", "hm"):
    bare, upstream, allm = res[(c, "bare")], res[(c, "upstream")], res[(c, "all")]
    print(f"== {c}: {len(names[c])} neusis modules")
    print(f"  bare      {bare}")
    print(f"  upstream  {'same as bare' if upstream == bare else upstream}")
    print(f"  all       {'same as bare' if allm == bare else ('same as upstream' if allm == upstream else allm)}")
    if (c, "all-but") in res:
        print(f"  all but the tools exported apart and secrets  {'same as bare' if res[(c, 'all-but')] == bare else res[(c, 'all-but')]}")
    for (cc, n), v in sorted(res.items()):
        if cc != c or n in ("bare", "upstream", "all", "all-but"):
            continue
        ref = bare if n.startswith("up:") else upstream
        if v != ref:
            print(f"  NOT INERT {n:40s} {v if v.startswith('ERROR') else 'derivation differs'}")
    inert = sum(1 for (cc, n), v in res.items() if cc == c and n not in ("bare", "upstream", "all", "all-but") and v == (bare if n.startswith("up:") else upstream))
    print(f"  inert: {inert} of {len(names[c]) + (len(names['up']) if c != 'hm' else 0)}")
PY
