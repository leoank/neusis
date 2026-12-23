#!/usr/bin/env bash
# RUN-20261223-03nypn: a capability (a module and a package it installs) defined in a fleet's
# flake, then in the library's with and without the library's nixpkgs following the fleet's.
# Is the fleet's machine the same derivation? Eval only.
# Run from the repo root: nix develop -c notes/runs/RUN-20261223-03nypn/run.sh
set -uo pipefail
root=$(git rev-parse --show-toplevel)
out=${YAJNA_RUN_DIR:-$(cd "$(dirname "$0")" && pwd)}
work=$(mktemp -d "${TMPDIR:-/tmp}/move-spike.XXXXXX")
trap 'rm -rf "$work"' EXIT
input() { nix eval --impure --raw --expr "(builtins.getFlake \"git+file://$root\").inputs.$1.outPath"; }
NIXPKGS=$(input nixpkgs) UNSTABLE=$(input nixpkgs-unstable) FP=$(input flake-parts)

# the capability, word for word the same wherever it is defined: a module that installs a
# package of the flake it is defined in, reached through that flake's closure. The package
# wraps hello, whose derivation differs between the two nixpkgs pins (a bare shell script's
# does not: bash and stdenvNoCC are the same derivations in both).
capability='
    perSystem = { pkgs, ... }: { packages.tool = pkgs.writeShellScriptBin "tool" "${pkgs.hello}/bin/hello"; };
    flake.nixosModules.capability = { lib, config, pkgs, ... }: {
      options.capability.enable = lib.mkEnableOption "the capability";
      config = lib.mkIf config.capability.enable {
        environment.systemPackages = [ self.packages.${pkgs.stdenv.hostPlatform.system}.tool ];
      };
    };'
machine='
    flake.nixosConfigurations.box = inputs.nixpkgs.lib.nixosSystem {
      modules = [
        CAPABILITY
        {
          capability.enable = true;
          nixpkgs.hostPlatform = "x86_64-linux";
          fileSystems."/" = { device = "/dev/disk/by-label/nixos"; fsType = "ext4"; };
          boot.loader.grub.enable = false;
          system.stateVersion = "25.11";
        }
      ];
    };'

mkdir -p "$work/library"
cat > "$work/library/flake.nix" <<NIX
{
  inputs.nixpkgs.url = "path:$NIXPKGS";
  inputs.flake-parts.url = "path:$FP";
  outputs = inputs@{ self, ... }: inputs.flake-parts.lib.mkFlake { inherit inputs; } {
    systems = [ "x86_64-linux" ];
$capability
  };
}
NIX
fleet() { # dir, library input line or empty, does the fleet define the capability, where the machine takes it from
  mkdir -p "$work/$1"
  cat > "$work/$1/flake.nix" <<NIX
{
  inputs.nixpkgs.url = "path:$UNSTABLE";
  inputs.flake-parts.url = "path:$FP";
  $2
  outputs = inputs@{ self, ... }: inputs.flake-parts.lib.mkFlake { inherit inputs; } {
    systems = [ "x86_64-linux" ];
$3
${machine/CAPABILITY/$4}
  };
}
NIX
}
fleet in-fleet "" "$capability" "self.nixosModules.capability"
fleet moved-follows "inputs.library = { url = \"path:$work/library\"; inputs.nixpkgs.follows = \"nixpkgs\"; };" "" "inputs.library.nixosModules.capability"
fleet moved-own-pin "inputs.library.url = \"path:$work/library\";" "" "inputs.library.nixosModules.capability"

{
  echo "the fleet's nixpkgs is the locked nixpkgs-unstable, the library's the locked nixpkgs (26.11)"
  printf '%-16s %-58s %s\n' fleet "machine (toplevel)" "the capability's package"
  for f in in-fleet moved-follows moved-own-pin; do
    nix eval --impure --raw --expr "
      let f = builtins.getFlake \"path:$work/$f\"; b = f.nixosConfigurations.box.config;
          tool = builtins.head (builtins.filter (p: (p.pname or p.name or \"\") == \"tool\") b.environment.systemPackages);
      in \"\${builtins.baseNameOf b.system.build.toplevel.drvPath} \${builtins.baseNameOf tool.drvPath}\"" 2>"$work/err" \
      | awk -v f="$f" '{ printf "%-16s %-58s %s\n", f, $1, $2 }' || echo "$f ERROR $(grep -m1 -A2 error: "$work/err" | tr '\n' ' ' | cut -c1-300)"
  done
} | tee "$out/result.txt"
awk 'NR>2 { m[$1]=$2; p[$1]=$3 } END {
  print "in-fleet vs moved-follows:  machine " (m["in-fleet"]==m["moved-follows"] ? "EQUAL" : "DIFFERENT") ", package " (p["in-fleet"]==p["moved-follows"] ? "EQUAL" : "DIFFERENT")
  print "in-fleet vs moved-own-pin:  machine " (m["in-fleet"]==m["moved-own-pin"] ? "EQUAL" : "DIFFERENT") ", package " (p["in-fleet"]==p["moved-own-pin"] ? "EQUAL" : "DIFFERENT") }' "$out/result.txt" | tee -a "$out/result.txt"
