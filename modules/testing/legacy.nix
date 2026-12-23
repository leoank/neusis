# The helpers' old names, until the last test file is rewritten.
{ self, ... }:
let
  t = self.neusis.lib.tests;
in
{
  flake.neusis.lib.tests = {
    evalHm =
      { pkgs, modules }:
      t.eval.home {
        inherit modules;
        inherit (pkgs.stdenv.hostPlatform) system;
      };
    evalDarwin = t.eval.darwin;
    evalNixos = t.eval.nixos;
    evalMachine = t.eval.machine;
    seededBuilders = t.builds.seeded;
    mkVmTest =
      pkgs: { name, ... }@args: pkgs.testers.runNixOSTest (args // { name = "neusis-${name}"; });
  };
}
