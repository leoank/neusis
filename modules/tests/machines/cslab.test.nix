# Invariants of the lab's servers (machines/cslab.nix): home-only machines, the lab manages
# their systems; ank's home in /home/ank, a lean server home without the services that need
# tokens, since it has no home secrets.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      servers = [
        "oppy"
        "spirit"
        "karkinos"
      ];
      home = name: self.homeConfigurations."ank@${name}".config;
      oppy = home "oppy";
    in
    {
      tests.machine-cslab = {
        # A home each, and no system.
        test-homes-only = {
          expr = {
            homes = lib.filter (n: lib.elem (lib.last (lib.splitString "@" n)) servers) (
              builtins.attrNames self.homeConfigurations
            );
            systems = lib.filter (n: lib.elem n servers) (
              builtins.attrNames self.nixosConfigurations ++ builtins.attrNames self.darwinConfigurations
            );
            platform = map (n: self.neusis.machines.${n}.system) servers;
          };
          expected = {
            homes = [
              "ank@karkinos"
              "ank@oppy"
              "ank@spirit"
            ];
            systems = [ ];
            platform = [
              "x86_64-linux"
              "x86_64-linux"
              "x86_64-linux"
            ];
          };
        };

        # ank in /home/ank, each home named after its server; no kitty GUI, no home secrets,
        # and no saarthi node or sandhi, which need them.
        test-lean-home-without-secrets = {
          expr = {
            user = oppy.home.username;
            dir = oppy.home.homeDirectory;
            names = map (n: (home n).ank.host.name) servers;
            kitty = oppy.programs.kitty.enable;
            secrets = oppy ? age;
            saarthi = oppy ? services && oppy.services ? saarthi-node;
            failed = t.failedAssertions oppy;
          };
          expected = {
            user = "ank";
            dir = "/home/ank";
            names = servers;
            kitty = false;
            secrets = false;
            saarthi = false;
            failed = [ ];
          };
        };
      };
    };
}
