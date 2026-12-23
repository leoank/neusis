# Consumer smoke test for the public API: a fresh flake that imports only `flakeModules.default`
# and declares a user and a lab with one NixOS machine gets the machine, the user's home and the
# lib, from neusis's modules, with no wiring of its own.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      f = t.fixtures;

      consumer = t.evalFleet {
        users.alice = {
          fullName = "Alice Consumer";
          shell = "zsh";
          homes.box = [ f.aliceBundle ];
        };
        labs.lab = {
          access = {
            roles.admin = [
              "login"
              "sudo"
            ];
            bindings = [
              {
                users = [ "alice" ];
                role = "admin";
              }
            ];
          };
          inherit (f.lab) secrets homeStateVersion;
          machines.box = {
            inherit (f) hostPubkey;
            module = {
              imports = [ f.nixosBase ];
              services.openssh.enable = true;
              programs.zsh.enable = true;
              # a neusis module, imported by the builders
              neusis.remote-access.enable = true;
            };
          };
        };
      };

      box = consumer.nixosConfigurations.box.config;
    in
    {
      tests.flake-modules = {
        test-exported-flake-modules = {
          expr = builtins.attrNames self.flakeModules;
          expected = [
            "agenix"
            "default"
            "terranix"
          ];
        };

        test-default-module-gives-a-consumer-the-lib-and-no-modules-of-its-own = {
          expr = {
            lib = builtins.attrNames consumer.neusis.lib;
            build = builtins.attrNames consumer.neusis.lib.build;
            nixosModules = consumer.nixosModules or { };
          };
          expected = {
            lib = [
              "access"
              "autoUpdate"
              "build"
              "labs"
              "modules"
            ];
            build = [
              "darwin"
              "fleet"
              "home"
              "nixos"
            ];
            nixosModules = { };
          };
        };

        test-consumer-machine-builds-from-its-lab = {
          expr = {
            hosts = builtins.attrNames consumer.nixosConfigurations;
            hostName = box.networking.hostName;
            alice = box.users.users.alice.isNormalUser;
            wheel = builtins.elem "wheel" box.users.users.alice.extraGroups;
            hmUsers = builtins.attrNames box.home-manager.users;
            et = box.services.eternal-terminal.enable;
            failed = t.failedAssertions box;
          };
          expected = {
            hosts = [ "box" ];
            hostName = "box";
            alice = true;
            wheel = true;
            hmUsers = [ "alice" ];
            et = true;
            failed = [ ];
          };
        };
      };
    };
}
