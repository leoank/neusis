# `neusis ts` (neusis-ts.sh), installed by a machine with tailnets and by a home that administers
# some. The same package in both, so it does not matter which is first on PATH.
{ ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      packages.neusis-ts = pkgs.writeShellApplication {
        name = "neusis-ts";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnugrep
        ];
        text = builtins.readFile ./neusis-ts.sh;
        meta.description = "Switch a machine's tailnet, and administer tailnets";
      };
    };
}
