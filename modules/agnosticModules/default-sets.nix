# `nixosModules.default` and `darwinModules.default`: every module of that class. The builders
# import them (ADR-0041), so a machine file only enables things and sets data; a module changes
# nothing until it is enabled, and default-sets.test.nix holds that by comparing derivations.
#
# Imported by name instead, since they act on import: `secrets` (agenix-rekey asserts a master
# identity as soon as it is loaded) and `oci-guest` (nixpkgs' OCI profile).
{ config, lib, ... }:
let
  allBut = names: modules: {
    imports = lib.attrValues (removeAttrs modules ([ "default" ] ++ names));
  };
in
{
  flake.nixosModules.default = allBut [ "secrets" "oci-guest" ] config.flake.nixosModules;
  flake.darwinModules.default = allBut [ "secrets" ] config.flake.darwinModules;
}
