# `nixosModules.default`, `darwinModules.default` and `homeModules.default`: every module of
# that class. The builders
# import them (ADR-0041), so a machine file or a home bundle only enables things and sets data; a module changes
# nothing until it is enabled, and default-sets.test.nix holds that by comparing derivations.
#
# Imported by name instead, since they act on import: `secrets` (agenix-rekey asserts a master
# identity as soon as it is loaded), `oci-guest` (nixpkgs' OCI profile) and `mac-app-util`.
{
  config,
  inputs,
  lib,
  ...
}:
let
  allBut = names: modules: {
    imports = lib.attrValues (removeAttrs modules ([ "default" ] ++ names));
  };
in
{
  # declares `flake.homeModules`, so other files can add to it
  imports = lib.optional (inputs ? home-manager) inputs.home-manager.flakeModules.home-manager;

  flake.nixosModules.default = allBut [ "secrets" "oci-guest" ] config.flake.nixosModules;
  flake.darwinModules.default = allBut [ "secrets" ] config.flake.darwinModules;
  flake.homeModules.default = allBut [
    "secrets"
    "mac-app-util"
  ] config.flake.homeModules;
}
