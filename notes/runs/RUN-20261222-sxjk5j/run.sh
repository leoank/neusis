#!/usr/bin/env bash
# RUN-20261222-sxjk5j: the test harness handed to a consumer as a flakeModule that takes the
# library's flake. Does nix-unit, on the consumer, run the consumer's own case and an inert
# case over the consumer's modules, on the consumer's nixpkgs? Eval only.
# Run from the repo root: nix develop -c notes/runs/RUN-20261222-sxjk5j/run.sh
set -uo pipefail
root=$(git rev-parse --show-toplevel)
out=${YAJNA_RUN_DIR:-$(cd "$(dirname "$0")" && pwd)}
work=$(mktemp -d "${TMPDIR:-/tmp}/harness-spike.XXXXXX")
trap 'rm -rf "$work"' EXIT
flake="(builtins.getFlake \"git+file://$root\")"
input() { nix eval --impure --raw --expr "$flake.inputs.$1.outPath"; }
NIXPKGS=$(input nixpkgs) UNSTABLE=$(input nixpkgs-unstable) FP=$(input flake-parts)
sys=$(nix eval --impure --raw --expr builtins.currentSystem)
nixunit=$(nix build --no-link --print-out-paths --impure --expr "$flake.inputs.nixpkgs.legacyPackages.$sys.nix-unit")/bin/nix-unit

mkdir -p "$work/lib"
cat > "$work/lib/flake.nix" <<NIX
{
  inputs.nixpkgs.url = "path:$NIXPKGS";
  inputs.flake-parts.url = "path:$FP";
  outputs = inputs@{ self, ... }: inputs.flake-parts.lib.mkFlake { inherit inputs; } {
    systems = [ "$sys" ];
    flake.flakeModules.testing = import ./_harness.nix { library = self; };
    flake.fixtures.nixosBase = {
      nixpkgs.hostPlatform = "x86_64-linux";
      fileSystems."/" = { device = "/dev/disk/by-label/nixos"; fsType = "ext4"; };
      boot.loader.grub.enable = false;
      system.stateVersion = "25.11";
    };
  };
}
NIX
cat > "$work/lib/_harness.nix" <<'NIX'
# The harness. `library` is the library's flake; `inputs` and `config` are the importing flake's.
{ library }:
{ inputs, lib, config, flake-parts-lib, ... }:
let
  evalNixos = modules: (inputs.nixpkgs.lib.nixosSystem { modules = [ library.fixtures.nixosBase ] ++ modules; }).config;
  root = modules: (evalNixos modules).system.build.toplevel.drvPath;
in
{
  options.perSystem = flake-parts-lib.mkPerSystemOption {
    options.tests = lib.mkOption {
      type = lib.types.lazyAttrsOf (lib.types.lazyAttrsOf lib.types.raw);
      default = { };
    };
  };
  # stands for flake.neusis.modules.nixos: what the consumer adds to every machine
  options.flake = flake-parts-lib.mkSubmoduleOptions {
    fleetModules = lib.mkOption { type = lib.types.listOf lib.types.deferredModule; default = [ ]; };
    testLib = lib.mkOption { type = lib.types.raw; };
  };
  config = {
    transposition.tests = { };
    flake.testLib = { inherit evalNixos; };
    perSystem.tests.harness = {
      test-fleet-modules-are-inert = { expr = root config.flake.fleetModules; expected = root [ ]; };
      test-nixpkgs-is-the-consumers = { expr = (evalNixos [ ]).system.nixos.release; expected = "27.05"; };
    };
  };
}
NIX
consumer() { # dir, body of the consumer's module
  mkdir -p "$work/$1"
  cat > "$work/$1/flake.nix" <<NIX
{
  inputs.nixpkgs.url = "path:$UNSTABLE";
  inputs.flake-parts.url = "path:$FP";
  inputs.library.url = "path:$work/lib";
  outputs = inputs@{ self, ... }: inputs.flake-parts.lib.mkFlake { inherit inputs; } {
    systems = [ "$sys" ];
    imports = [ inputs.library.flakeModules.testing ];
    # a capability grown in the fleet
    flake.nixosModules.mine = { lib, config, ... }: {
      options.mine.enable = lib.mkEnableOption "mine";
      config = $2;
    };
    flake.fleetModules = [ self.nixosModules.mine ];
    # the fleet's own case for it, beside the module
    perSystem.tests.mine.test-enabled-writes-the-file = {
      expr = (self.testLib.evalNixos [ self.nixosModules.mine { mine.enable = true; } ]).environment.etc."mine".text;
      expected = "on";
    };
  };
}
NIX
}
consumer good 'lib.mkIf config.mine.enable { environment.etc."mine".text = "on"; }'
consumer bad '{ environment.etc."mine".text = "on"; }'

{
  echo "$(basename "$(dirname "$(dirname "$nixunit")")" | cut -c34-) on $sys; library on the fleet's nixpkgs (26.11), consumers on its nixpkgs-unstable"
  for c in good bad; do
    echo "== consumer '$c'"
    "$nixunit" --impure --expr "(builtins.getFlake \"path:$work/$c\").tests.$sys" 2>&1 | grep -E "^(✅|❌|🎉|😢)|/nix/store/.*-nixos-system|error:" | sed -E 's|/nix/store/[a-z0-9]{32}-|<store>/|g' | cut -c1-200
    echo "exit ${PIPESTATUS[0]}"
  done
} | tee "$out/result.txt"
