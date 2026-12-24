# `neusis`, the command (ADR-0049): a core with the repo group, which runs `neusis <name>` as the
# executable neusis-<name> on PATH. A capability that has an extension installs it when it is
# enabled and sets `neusis.cli.enable`, so a machine's commands are those of what it runs.
#
# Also `nix run github:leoank/neusis#neusis`, and `neusis-machine`, the operator's extension, for
# a fleet repository's dev shell.
{
  self,
  lib,
  flake-parts-lib,
  ...
}:
let
  options.neusis.cli.enable = lib.mkEnableOption "`neusis`, which runs the commands this machine's capabilities install";
  core = pkgs: self.packages.${pkgs.stdenv.hostPlatform.system}.neusis;
in
{
  perSystem =
    { pkgs, config, ... }:
    let
      program = import ./_package.nix { inherit pkgs; };
    in
    {
      packages.neusis = program {
        program = "core";
        name = "neusis";
        description = "Scaffold and check a neusis fleet repository, and run a machine's neusis commands";
      };
      packages.neusis-machine = program {
        program = "machine";
        name = "neusis-machine";
        description = "Install, bootstrap and deploy a neusis fleet's NixOS machines";
        tools = [ config.packages.fleet-diff ];
      };
    };

  # What the wizard says of an option, from the schema itself: `cli/internal/schema`.
  flake.neusis.lib.cli.schema = import ../../cli/internal/schema/extract.nix {
    inherit lib flake-parts-lib;
  };

  flake.systemModules.cli =
    { config, pkgs, ... }:
    {
      inherit options;
      config.environment.systemPackages = lib.mkIf config.neusis.cli.enable [ (core pkgs) ];
    };

  # keyed: capabilities import it, and homeModules.default does too
  flake.homeModules.cli = {
    key = "${self}#homeModules.cli";
    imports = [
      (
        { config, pkgs, ... }:
        {
          inherit options;
          config.home.packages = lib.mkIf config.neusis.cli.enable [ (core pkgs) ];
        }
      )
    ];
  };
}
