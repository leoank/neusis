# Tests for the lib's queries (_labs.nix) on made-up labs: a machine is stated once and found by
# name, builders are resolved across `builds.from`, deploy groups gather the machines that name
# them, and contradictions are reported.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      f = t.fixtures;

      machine = m: { inherit (f) hostPubkey; } // m;
      lab = {
        homeStateVersion = "25.11";
      };
      two = t.evalFleet {
        users.alice.fullName = "Alice Fixture";
        labs.one = lab // {
          builds.from = [
            "two"
            "one"
          ];
          deployGroups = {
            canary = { };
            stable = {
              after = "canary";
              soakHours = 24;
            };
          };
          machines = {
            a = machine {
              deployGroup = "canary";
              builder.order = 2;
            };
            b = machine {
              deployGroup = "stable";
            };
            c = machine {
              deployGroup = "canary";
              ci = false;
            };
          };
        };
        labs.two = lab // {
          machines.d = machine {
            system = "aarch64-linux";
            manage = "homes";
            builder = {
              hostName = "d.two.internal";
              clients = [ "a" ];
              order = 1;
            };
          };
        };
      };
      labs = two.neusis.lib.labs;
      problemsOf = data: (t.evalFleet data).neusis.lib.labs.problems;
    in
    {
      tests.core-labs = {
        test-machines-carry-their-name-and-lab = {
          expr = lib.mapAttrs (_: m: "${m.name}@${m.lab}") two.neusis.machines;
          expected = {
            a = "a@one";
            b = "b@one";
            c = "c@one";
            d = "d@two";
          };
        };

        test-a-hostname-in-two-labs-is-an-error = {
          expr =
            (t.evalFleet {
              labs.one = lab // {
                machines.a = machine { };
              };
              labs.two = lab // {
                machines.a = machine { };
              };
            }).neusis.machines.a.name;
          expectedError.msg = "machine `a` is in more than one lab: one, two";
        };

        test-an-unknown-machine-is-named = {
          expr = labs.machine "e";
          expectedError.msg = "no machine `e`";
        };

        test-builders-come-from-the-named-labs-in-order = {
          expr = {
            one = map (b: b.hostName) (labs.builders "one");
            two = labs.builders "two";
            d = {
              inherit (lib.head (labs.builders "one")) systems clients name;
            };
          };
          expected = {
            one = [
              "d.two.internal"
              "a"
            ];
            two = [ ];
            d = {
              systems = [ "aarch64-linux" ];
              clients = [ "a" ];
              name = "d";
            };
          };
        };

        test-deploy-groups-gather-the-machines-that-name-them = {
          expr = lib.mapAttrs (_: g: {
            machines = map (m: m.name) g.machines;
            notInCi = map (m: m.name) g.notInCi;
          }) (labs.deployGroups "one");
          expected = {
            canary = {
              machines = [
                "a"
                "c"
              ];
              notInCi = [ "c" ];
            };
            stable = {
              machines = [ "b" ];
              notInCi = [ ];
            };
          };
        };

        test-ci-matrix-spans-the-labs = {
          expr = map (e: "${e.group}/${e.host}: ${toString e.checks}") (labs.ciMatrix two.checks);
          expected = [
            "canary/a: nixos-a"
            "stable/b: nixos-b"
          ];
        };

        test-promotion-plan-has-every-group = {
          expr = labs.promotionPlan;
          expected = {
            canary = {
              branch = "deploy/canary";
              after = null;
              soakHours = 0;
              members = [
                {
                  host = "a";
                  kind = "nixos";
                }
                {
                  host = "c";
                  kind = "nixos";
                }
              ];
            };
            stable = {
              branch = "deploy/stable";
              after = "canary";
              soakHours = 24;
              members = [
                {
                  host = "b";
                  kind = "nixos";
                }
              ];
            };
          };
        };

        test-problems-name-what-does-not-exist = {
          expr = problemsOf {
            labs.one = lab // {
              access.bindings = [
                {
                  users = [ "nobody" ];
                  role = "admin";
                }
              ];
              builds.from = [ "three" ];
              deployGroups.stable.after = "canary";
              machines.a = machine { deployGroup = "nightly"; };
            };
          };
          expected = [
            "lab `one`: deploy group `stable`: `after` names unknown group `canary`"
            "lab `one`: `builds.from` names `three`, which is no lab"
            "lab `one`: a binding names the user `nobody`, who is not in flake.neusis.users"
            "lab `one`: a binding names the role `admin`, which the lab does not have"
            "lab `one`: machine `a` follows the deploy group `nightly`, which the lab does not have"
          ];
        };

        test-valid-labs-have-no-problems = {
          expr = labs.problems;
          expected = [ ];
        };
      };
    };
}
