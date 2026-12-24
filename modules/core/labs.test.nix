# Tests for the lib's queries (_labs.nix) on made-up labs: a machine is stated once and found by
# name, builders are resolved across `builds.from`, deploy groups gather the machines that name
# them, and contradictions are reported.
{ ... }:
{
  tests =
    { t, lib, ... }:
    let
      f = t.fixtures;

      machine = m: { inherit (f) hostPubkey; } // m;
      lab = {
        homeStateVersion = "25.11";
      };
      two = t.eval.fleet {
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
    in
    {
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
          (t.eval.fleet {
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
          "one/canary" = {
            lab = "one";
            branch = "deploy/one/canary";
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
            # its own machine in CI, and the one of the group that trails it
            waitsFor = [
              "a"
              "b"
            ];
          };
          "one/stable" = {
            lab = "one";
            branch = "deploy/one/stable";
            after = "one/canary";
            soakHours = 24;
            members = [
              {
                host = "b";
                kind = "nixos";
              }
            ];
            waitsFor = [ "b" ];
          };
        };
      };

      # one group's promotion would move the other's machines
      test-groups-may-not-share-a-branch = {
        expr =
          (t.eval.fleet {
            labs.one = lab // {
              deployGroups.canary.branch = "deploy/canary";
            };
            labs.two = lab // {
              deployGroups.canary.branch = "deploy/canary";
            };
          }).neusis.lib.labs.promotionPlan;
        expectedError.msg = "deploy/canary: one/canary, two/canary";
      };

      test-problems-name-what-does-not-exist = {
        expr =
          (t.eval.fleet {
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
          }).neusis.lib.labs.problemsIn
            "one";
        expected = [
          "deploy group `stable`: `after` names unknown group `canary`"
          "`builds.from` names `three`, which is no lab"
          "a binding names the user `nobody`, who is not in flake.neusis.users"
          "a binding names the role `admin`, which the lab does not have"
          "machine `a` follows the deploy group `nightly`, which the lab does not have"
        ];
      };

      test-valid-labs-have-no-problems = {
        expr = lib.concatMap labs.problemsIn [
          "one"
          "two"
        ];
        expected = [ ];
      };
    };
}
