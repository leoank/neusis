#!/usr/bin/env bash
# RUN-20261222-s1w92h: are the other upstream modules the fleet imports without effect when
# imported alone into a bare fixture machine or home? Eval only.
# Run from the repo root: nix develop -c notes/runs/RUN-20261222-s1w92h/run.sh
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=${YAJNA_RUN_DIR:-$(cd "$(dirname "$0")" && pwd)}
ROOT=$root python3 - <<'PY' | tee "$out/result.txt"
import concurrent.futures as cf, os, subprocess

root = os.environ["ROOT"]
PRE = f'''let
  f = builtins.getFlake "git+file://{root}";
  t = f.neusis.lib.tests;
  i = f.inputs;
  pkgs = import i.nixpkgs {{ system = "aarch64-darwin"; overlays = builtins.attrValues f.overlays; config.allowUnfree = true; }};
  lpkgs = import i.nixpkgs {{ system = "x86_64-linux"; overlays = builtins.attrValues f.overlays; config.allowUnfree = true; }};
  root = {{
    nixos = ms: (t.evalNixos {{ modules = ms; }}).system.build.toplevel.drvPath;
    darwin = ms: (t.evalDarwin {{ modules = ms; }}).system.build.toplevel.drvPath;
    hm = ms: (t.evalHm {{ inherit pkgs; modules = ms; }}).home.activationPackage.drvPath;
    hmlinux = ms: (t.evalHm {{ pkgs = lpkgs; modules = ms; }}).home.activationPackage.drvPath;
  }};
in '''
MODS = {
    "nixos": ["sandhi.nixosModules.sandhi", "sandhi.nixosModules.sandhi-relay", "saarthi.nixosModules.saarthi-hub",
              "nitya.nixosModules.server", "nitya.nixosModules.token-probe", "anvesana.nixosModules.anvesana-monitor",
              "disko.nixosModules.disko", "bootvine.nixosModules.default"],
    "darwin": ["sandhi.darwinModules.sandhi", "anvesana.darwinModules.anvesana-monitor", "nix-homebrew.darwinModules.nix-homebrew"],
    "hm": ["sandhi.homeModules.sandhi", "saarthi.homeModules.saarthi-node", "nitya.homeModules.node",
           "yajna.homeManagerModules.node", "yajna.homeManagerModules.hub", "stylix.homeModules.stylix",
           "mac-app-util.homeManagerModules.default", "agenix.homeManagerModules.default"],
    "hmlinux": ["sandhi.homeModules.sandhi", "saarthi.homeModules.saarthi-node", "nitya.homeModules.node",
                "yajna.homeManagerModules.node", "yajna.homeManagerModules.hub", "stylix.homeModules.stylix"],
}

def ev(body):
    r = subprocess.run(["nix", "eval", "--impure", "--raw", "--expr", PRE + body], capture_output=True, text=True)
    if r.returncode == 0:
        return r.stdout
    lines = [l.strip() for l in r.stderr.splitlines() if l.strip()]
    at = max((n for n, l in enumerate(lines) if l.startswith("error:")), default=0)
    return "ERROR " + " ".join(lines[at : at + 3])[:260]

jobs = {(c, "bare"): f"root.{c} [ ]" for c in MODS}
for c, ms in MODS.items():
    for m in ms:
        jobs[(c, m)] = f"root.{c} [ i.{m} ]"
with cf.ThreadPoolExecutor(6) as ex:
    res = dict(zip(jobs, ex.map(ev, jobs.values())))
for c, ms in MODS.items():
    print(f"== {c} (bare {os.path.basename(res[(c, 'bare')])[:32]})")
    for m in ms:
        v = res[(c, m)]
        print(f"  {'inert     ' if v == res[(c, 'bare')] else 'NOT INERT '} {m:44s} {'' if v == res[(c, 'bare')] else (v if v.startswith('ERROR') else 'derivation differs')}")
PY
