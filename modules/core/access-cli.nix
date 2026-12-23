# `neusis access` (neusis-access.sh), for a fleet repository's dev shell: it reads the fleet.
{ ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      packages.neusis-access = pkgs.writeShellApplication {
        name = "neusis-access";
        # nix is the machine's own
        runtimeInputs = [
          pkgs.coreutils
          pkgs.jq
          pkgs.unixtools.column
        ];
        # the $ in single quotes are jq's variables
        excludeShellChecks = [ "SC2016" ];
        text = builtins.readFile ./neusis-access.sh;
        meta.description = "Show who may do what on which machine of a fleet, and why";
      };
    };
}
