# Tests for the `flake.neusis` schema (neusis-options.nix),
# evaluated the way a consumer would: a fresh flake-parts evaluation that
# imports only the options module.
{ self, inputs, ... }:
{
  perSystem =
    { lib, ... }:
    let
      f = self.neusis.lib.tests.fixtures;

      # Evaluate the options module plus `modules`; return `flake.neusis`.
      evalOptions =
        modules:
        (inputs.flake-parts.lib.evalFlakeModule { inherit inputs; } {
          imports = [ ../lib/neusis-options.nix ] ++ modules;
          systems = [ ];
        }).config.flake;

      basic = evalOptions [
        {
          flake.neusis.users.alice.fullName = "Alice Fixture";
          flake.neusis.labs.lab.machines.box.hostPubkey = f.hostPubkey;
        }
      ];

      # a machine `box` of a lab, as given
      boxOf =
        box:
        (evalOptions [ { flake.neusis.labs.lab.machines = { inherit box; }; } ])
        .neusis.labs.lab.machines.box;
    in
    {
      tests.core-schema = {
        test-user-defaults = {
          expr = {
            inherit (basic.neusis.users.alice)
              username
              shell
              sshKeys
              homes
              ;
            bundles = basic.neusis.users.alice.bundles;
          };
          expected = {
            username = "alice";
            shell = "bash";
            sshKeys = [ ];
            homes = { };
            bundles = { };
          };
        };

        test-user-fields-merge-across-modules = {
          expr =
            let
              merged = evalOptions [
                { flake.neusis.users.alice.fullName = "Alice Fixture"; }
                { flake.neusis.users.alice.shell = "zsh"; }
                { flake.neusis.users.alice.bundles.a = { }; }
                { flake.neusis.users.alice.bundles.b = { }; }
              ];
            in
            {
              inherit (merged.neusis.users.alice) fullName shell;
              bundles = builtins.attrNames merged.neusis.users.alice.bundles;
            };
          expected = {
            fullName = "Alice Fixture";
            shell = "zsh";
            bundles = [
              "a"
              "b"
            ];
          };
        };

        test-machine-defaults = {
          expr = {
            inherit (basic.neusis.labs.lab.machines.box)
              system
              manage
              computerName
              primaryUser
              nixpkgs
              deployGroup
              ci
              builder
              specialArgs
              ;
          };
          expected = {
            system = "x86_64-linux";
            manage = "system";
            computerName = null;
            primaryUser = null;
            nixpkgs = null;
            deployGroup = null;
            ci = true;
            builder = null;
            specialArgs = { };
          };
        };

        test-machine-host-pubkey-is-required = {
          expr = (boxOf { }).hostPubkey;
          expectedError = {
            type = "ThrownError";
            msg = "hostPubkey";
          };
        };

        test-machine-system-must-be-a-string = {
          expr = (boxOf { system = 42; }).system;
          expectedError = {
            type = "ThrownError";
            msg = "not of type";
          };
        };

        test-a-builder-defaults-to-its-machine = {
          expr = {
            inherit
              ((boxOf {
                system = "aarch64-linux";
                builder = { };
              }).builder
              )
              hostName
              sshUser
              systems
              clients
              ;
          };
          expected = {
            hostName = "box";
            sshUser = "nixremote";
            systems = [ "aarch64-linux" ];
            clients = null;
          };
        };

        test-machines-are-derived-and-read-only = {
          expr = {
            box = { inherit (basic.neusis.machines.box) name lab; };
            written =
              (builtins.tryEval (evalOptions [ { flake.neusis.machines.box = { }; } ]).neusis.machines).success;
          };
          expected = {
            box = {
              name = "box";
              lab = "lab";
            };
            written = false;
          };
        };

        # A lab can be written from many files: its machines, its access, its secrets.
        test-a-lab-merges-across-files = {
          expr =
            let
              l =
                (evalOptions [
                  { flake.neusis.labs.lab.machines.a.hostPubkey = f.hostPubkey; }
                  { flake.neusis.labs.lab.machines.b.hostPubkey = f.hostPubkey; }
                  { flake.neusis.labs.lab.access.roles.admin = [ "sudo" ]; }
                ]).neusis.labs.lab;
            in
            {
              machines = builtins.attrNames l.machines;
              inherit (l.access) roles bindings;
              inherit (l) secrets;
            };
          expected = {
            machines = [
              "a"
              "b"
            ];
            roles.admin = [ "sudo" ];
            bindings = [ ];
            secrets = null;
          };
        };

        test-lib-namespaces-merge-and-are-raw = {
          expr =
            (evalOptions [
              { flake.neusis.lib.foo.bar = 1; }
              { flake.neusis.lib.foo.baz = x: x; }
            ]).neusis.lib.foo.bar;
          expected = 1;
        };

        test-deploy-group-defaults = {
          expr = {
            inherit
              ((evalOptions [ { flake.neusis.labs.lab.deployGroups.canary = { }; } ])
                .neusis.labs.lab.deployGroups.canary
              )
              branch
              after
              soakHours
              pollPeriod
              ci
              ;
          };
          expected = {
            branch = "deploy/canary";
            after = null;
            soakHours = 0;
            pollPeriod = 60;
            ci = true;
          };
        };

        test-signers-are-typed = {
          expr =
            (evalOptions [
              {
                flake.neusis.labs.lab.signers = [
                  {
                    principal = "alice@example.com";
                    key = "ssh-ed25519 AAAA1";
                  }
                ];
              }
            ]).neusis.labs.lab.signers;
          expected = [
            {
              principal = "alice@example.com";
              key = "ssh-ed25519 AAAA1";
            }
          ];
        };
      };
    };
}
