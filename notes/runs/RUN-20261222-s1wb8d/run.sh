#!/usr/bin/env bash
# RUN-20261222-s1wb8d: a library flake whose flakeModule takes the library's own flake as an
# argument, and a consumer pinned to another nixpkgs. Whose nixpkgs builds the consumer's
# machine, and does the library's upstream module (comin, chosen by _class) arrive without the
# consumer declaring it? Eval only.
# Run from the repo root: nix develop -c notes/runs/RUN-20261222-s1wb8d/run.sh
set -euo pipefail
root=$(git rev-parse --show-toplevel)
out=${YAJNA_RUN_DIR:-$(cd "$(dirname "$0")" && pwd)}
work=$(mktemp -d "${TMPDIR:-/tmp}/consumer-spike.XXXXXX")
trap 'rm -rf "$work"' EXIT
input() { nix eval --impure --raw --expr "(builtins.getFlake \"git+file://$root\").inputs.$1.outPath"; }
NIXPKGS=$(input nixpkgs) UNSTABLE=$(input nixpkgs-unstable) FP=$(input flake-parts) COMIN=$(input comin)

mkdir -p "$work/lib" "$work/consumer"
cat > "$work/lib/flake.nix" <<NIX
{
  inputs.nixpkgs.url = "path:$NIXPKGS";
  inputs.flake-parts.url = "path:$FP";
  inputs.comin = { url = "path:$COMIN"; inputs.nixpkgs.follows = "nixpkgs"; };
  outputs = inputs@{ self, ... }: inputs.flake-parts.lib.mkFlake { inherit inputs; } {
    systems = [ "x86_64-linux" ];
    # the library uses its own flakeModule, as neusis would for its tests
    imports = [ (import ./_build.nix { library = self; }) ];
    flake.flakeModules.default = import ./_build.nix { library = self; };
    flake.marker = "from the library's flake";
    # a library module: picks its upstream module by class, reads its own flake by closure
    flake.nixosModules.probe = { _class, lib, ... }: {
      imports = [ inputs.comin."\${_class}Modules".comin ];
      options.probe.marker = lib.mkOption { type = lib.types.str; default = self.marker; };
    };
  };
}
NIX
cat > "$work/lib/_build.nix" <<'NIX'
# The builder. `library` is the library's flake, given when the flakeModule is defined;
# `inputs` are those of whichever flake imports the flakeModule.
{ library }:
{ inputs, ... }:
{
  flake.nixosConfigurations.box = inputs.nixpkgs.lib.nixosSystem {
    modules = [
      library.nixosModules.probe
      {
        nixpkgs.hostPlatform = "x86_64-linux";
        fileSystems."/" = { device = "/dev/disk/by-label/nixos"; fsType = "ext4"; };
        boot.loader.grub.enable = false;
        system.stateVersion = "25.11";
      }
    ];
  };
}
NIX
cat > "$work/consumer/flake.nix" <<NIX
{
  inputs.nixpkgs.url = "path:$UNSTABLE";
  inputs.flake-parts.url = "path:$FP";
  inputs.library.url = "path:$work/lib";
  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } {
    systems = [ "x86_64-linux" ];
    imports = [ inputs.library.flakeModules.default ];
  };
}
NIX

observe() { # flake dir
  nix eval --impure --json --expr "
    let f = builtins.getFlake \"path:$1\"; b = f.nixosConfigurations.box; in {
      toplevel = builtins.match \".*-nixos-system-.*\" b.config.system.build.toplevel.drvPath != null;
      nixpkgsUsed = toString b.pkgs.path;
      release = b.config.system.nixos.release;
      cominOptionPresent = b.options.services ? comin;
      ownCominInput = f.inputs ? comin;
      marker = b.config.probe.marker;
    }" 2>"$work/err" || { echo "ERROR $(grep -m1 -A2 'error:' "$work/err" | tr '\n' ' ' | cut -c1-300)"; }
}
{
  echo "library's nixpkgs   $NIXPKGS"
  echo "consumer's nixpkgs  $UNSTABLE"
  echo "library   $(observe "$work/lib")"
  echo "consumer  $(observe "$work/consumer")"
} | tee "$out/result.txt"
