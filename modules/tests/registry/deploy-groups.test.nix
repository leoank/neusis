# Pins anklab's deploy groups (modules/registry/deploy-groups/anklab.nix):
# canary (rogue, and curiosity out of CI) leads, stable (ghost001) trails it
# by a day, and every member is a machine the lab actually builds.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      groups = self.neusis.registry.deployGroups.anklab;
      built = map (m: m.hostname) (
        self.neusis.registry.machines.anklab.nixos ++ self.neusis.registry.machines.anklab.darwin
      );
    in
    {
      tests.registry-deploy-groups = {
        test-anklab-groups = {
          expr = lib.mapAttrs (_: g: {
            inherit (g)
              branch
              after
              soakHours
              pollPeriod
              ci
              ;
            machines = map (m: m.hostname) g.machines;
            notInCi = map (m: m.hostname) g.notInCi;
          }) groups;
          expected = {
            canary = {
              branch = "deploy/canary";
              after = null;
              soakHours = 0;
              pollPeriod = 60;
              ci = true;
              # curiosity on rogue's branch but out of CI (ADR-0029), so CI never builds its
              # kernel and it never holds back canary or stable
              machines = [
                "rogue"
                "curiosity"
              ];
              notInCi = [ "curiosity" ];
            };
            stable = {
              branch = "deploy/stable";
              after = "canary";
              soakHours = 24;
              pollPeriod = 60;
              ci = true;
              machines = [ "ghost001" ];
              notInCi = [ ];
            };
          };
        };

        test-anklab-groups-pass-the-checks = {
          expr = self.neusis.lib.autoUpdate.checkGroups groups;
          expected = [ ];
        };

        # What gates.yml builds before promoting each group: not curiosity (canary's notInCi).
        test-anklab-ci-matrix = {
          expr = self.neusis.lib.autoUpdate.ciMatrix {
            inherit groups;
            inherit (self) checks;
          };
          expected = [
            {
              host = "rogue";
              group = "canary";
              system = "aarch64-darwin";
              checks = [
                "darwin-rogue"
                "home-ank@rogue"
              ];
            }
            {
              host = "ghost001";
              group = "stable";
              system = "aarch64-linux";
              checks = [
                "home-ank@ghost001"
                "nixos-ghost001"
              ];
            }
          ];
        };

        # CI evaluates and builds nothing of curiosity's: no system, home or ISO check on any
        # system (T1 instantiates every check; the ISO is in legacyPackages, not packages).
        test-curiosity-has-no-checks = {
          expr = lib.concatMap (
            sys: lib.filter (n: lib.hasInfix "curiosity" n) (lib.attrNames self.checks.${sys})
          ) (lib.attrNames self.checks);
          expected = [ ];
        };

        test-every-member-is-built-by-the-lab = {
          expr = lib.filter (h: !(lib.elem h built)) (
            lib.concatMap (g: map (m: m.hostname) g.machines) (lib.attrValues groups)
          );
          expected = [ ];
        };
      };
    };
}
