# `flake.neusis.doctor` (_doctor.nix): what is wrong with a fleet's data, found by evaluating it.
# Errors stop the configurations; warnings do not.
{ self, inputs, ... }:
{
  tests =
    { t, lib, ... }:
    let
      f = t.fixtures;
      key = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIMzyOInpVSdaUDBcVq0Yl0V6bJcQp0m0x7cJ2hJt5n3k";
      fleetWith =
        change:
        t.eval.fleet (
          lib.recursiveUpdate {
            users = {
              inherit (f.users) alice;
            };
            labs.lab = lib.recursiveUpdate f.lab {
              access.bindings = [
                {
                  users = [ "alice" ];
                  role = "admin";
                }
              ];
              access.forbids = [ ];
              secrets.masterIdentities = [
                {
                  identity = "/k";
                  pubkey = key;
                }
              ];
              machines = lib.mapAttrs (_: _: { hostPubkey = key; }) f.lab.machines;
            };
          } change
        );
      doctor = change: map (i: "${i.severity} ${i.where}: ${i.message}") (fleetWith change).neusis.doctor;
    in
    {
      test-a-sound-fleet-has-nothing = {
        expr = doctor { };
        expected = [ ];
      };

      # `builtins.readFile ./host.pub`: a newline at its end, a comment or none
      test-a-key-read-from-a-file-is-a-key = {
        expr = doctor {
          labs.lab.machines.fixture.hostPubkey = key + "\n";
          labs.lab.machines.fixture-darwin.hostPubkey = key + " root@mac\n";
        };
        expected = [ ];
      };

      test-errors = {
        expr = doctor {
          users.alice = {
            homes.nowhere = [ ];
            sshKeys = [ /nonexistent/alice.pub ];
          };
          labs.lab.builds.from = [ "three" ];
        };
        expected = [
          "error labs.lab: `builds.from` names `three`, which is no lab"
          "error users.alice.homes: names the machine `nowhere`, which no lab has"
          "error users.alice.sshKeys: names the file `/nonexistent/alice.pub`, which does not exist"
        ];
      };

      test-warnings = {
        expr = doctor {
          users.dave.fullName = "Dave";
          labs.lab = {
            deployGroups.canary = { };
            secrets.masterIdentities = [
              {
                identity = "/k";
                pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA";
              }
            ];
            machines.fixture.hostPubkey = "ssh-ed25519 AAAA… replace me";
            machines.fixture-darwin.hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA";
            machines.fixture-darwin.primaryUser = "erin";
          };
        };
        expected = [
          "warning labs.lab.signers: nobody: machines and homes that update themselves deploy any commit on their branch"
          "warning labs.lab.secrets.masterIdentities: the public key of `/k` is a placeholder: no secret can be read back"
          "warning labs.lab.machines.fixture.hostPubkey: is not an SSH public key: put the machine's own (`ssh-keyscan -t ed25519 fixture`), which its secrets are encrypted to"
          "warning labs.lab.machines.fixture-darwin.hostPubkey: is a placeholder: put the machine's own (`ssh-keyscan -t ed25519 fixture-darwin`), which its secrets are encrypted to"
          "warning labs.lab.machines.fixture-darwin.primaryUser: `erin` is no user of flake.neusis.users"
          "warning users.dave: is in no lab's `access.bindings` and has no home: nothing is built for them"
        ];
      };

      # A flake without nix-darwin cannot have a Mac: a pin only the flake can bring.
      test-a-mac-needs-the-darwin-input = {
        expr =
          let
            flake =
              (inputs.flake-parts.lib.evalFlakeModule
                {
                  self = flake;
                  inputs = {
                    inherit (inputs) nixpkgs flake-parts;
                    self = flake;
                  };
                }
                {
                  imports = [ self.flakeModules.default ];
                  systems = [ "aarch64-darwin" ];
                  flake.neusis = {
                    users.alice.fullName = "Alice";
                    users.alice.homes.mac = [ ];
                    labs.lab = {
                      homeStateVersion = "25.11";
                      machines.mac = {
                        system = "aarch64-darwin";
                        hostPubkey = key;
                      };
                    };
                  };
                }
              ).config.flake;
          in
          map (i: "${i.where}: ${i.message}") flake.neusis.doctor;
        expected = [
          "labs.lab.machines.mac: is nix-darwin, and the flake has no input `darwin`"
          "users.alice.homes: needs home-manager, and the flake has no input `home-manager`"
        ];
      };

      test-an-error-stops-the-configurations = {
        expr = builtins.attrNames (fleetWith { users.alice.homes.nowhere = [ ]; }).homeConfigurations;
        expectedError.msg = "users.alice.homes: names the machine `nowhere`, which no lab has";
      };
    };
}
