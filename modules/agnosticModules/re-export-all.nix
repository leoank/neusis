# `flake.systemModules.<name>`: a module for NixOS and nix-darwin alike, written once and
# exported as both `flake.nixosModules.<name>` and `flake.darwinModules.<name>`. It picks its
# platform's parts, and the upstream module it sits on, from the `_class` module argument
# (ADR-0044). A module for one platform goes under that output directly, which gives it the
# `_class` that makes importing it into the other fail with a clear message.
#
# nix-darwin's flake-parts module declares `flake.darwinModules`, so modules set there directly
# merge with the ones exported here; a flake without nix-darwin gets a plain attribute.
{
  self,
  config,
  inputs,
  lib,
  flake-parts-lib,
  ...
}:
{
  imports = lib.optional (inputs ? darwin) inputs.darwin.flakeModules.default;

  options.flake = flake-parts-lib.mkSubmoduleOptions {
    systemModules = lib.mkOption {
      type = lib.types.lazyAttrsOf lib.types.deferredModule;
      default = { };
      # With a key, a module that is imported twice (by name, and by another module or a
      # default set) counts once. The key holds the flake's own path, so two flakes that ship
      # a module of one name still declare its options twice, which is an error.
      apply = lib.mapAttrs (
        name: module: {
          key = "${self}#systemModules.${name}";
          _file = "${self}#systemModules.${name}";
          imports = [ module ];
        }
      );
      description = "Modules for NixOS and nix-darwin alike, exported as `nixosModules` and `darwinModules`.";
    };
  };

  config.flake = {
    nixosModules = config.flake.systemModules;
    darwinModules = config.flake.systemModules;
  };
}
