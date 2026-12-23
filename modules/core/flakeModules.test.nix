# Consumer smoke test for the public API: a fresh flake that imports only `flakeModules.default`
# and declares a user and a lab with one NixOS machine gets the machine, the user's home and the
# lib, from neusis's modules, with no wiring of its own.
{ self, inputs, ... }:
{
  tests =
    {
      t,
      lib,
      system,
      ...
    }:
    let
      f = t.fixtures;

      consumer = t.eval.fleet {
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
      test-exported-flake-modules = {
        expr = builtins.attrNames self.flakeModules;
        expected = [
          "agenix"
          "default"
          "terranix"
          "testing"
        ];
      };

      # A plain flake-parts flake with the three pins a consumer owns: what agenix-rekey and
      # terranix need comes with the modules.
      test-the-other-modules-ask-a-consumer-for-no-inputs = {
        expr =
          let
            flake =
              (inputs.flake-parts.lib.evalFlakeModule
                {
                  self = {
                    inherit (consumer) nixosConfigurations;
                    outPath = "/consumer";
                  };
                  inputs = { inherit (inputs) nixpkgs home-manager flake-parts; };
                }
                {
                  imports = with self.flakeModules; [
                    agenix
                    terranix
                  ];
                  systems = [ system ];
                  perSystem.terranix.terranixConfigurations.demo.modules = [ { output.hello.value = "world"; } ];
                }
              ).config;
            here = flake.allSystems.${system};
          in
          {
            stack = here.packages ? demo;
            workdir = here.terranix.terranixConfigurations.demo.workdir;
            rekeys = builtins.attrNames here.agenix-rekey.nixosConfigurations;
          };
        expected = {
          stack = true;
          workdir = "infra/demo";
          rekeys = [ "box" ];
        };
      };

      # An installer image, say: a configuration of no lab stays an output and is no check.
      test-a-configuration-of-no-lab-is-no-check = {
        expr =
          let
            flake =
              (inputs.flake-parts.lib.evalFlakeModule
                {
                  self = flake // {
                    outPath = "/consumer";
                  };
                  inputs = { inherit (inputs) nixpkgs home-manager flake-parts; };
                }
                {
                  imports = [ self.flakeModules.default ];
                  systems = [ "x86_64-linux" ];
                  flake.nixosConfigurations.installer = consumer.nixosConfigurations.box;
                }
              ).config.flake;
          in
          {
            configurations = builtins.attrNames flake.nixosConfigurations;
            checks = builtins.attrNames flake.checks.x86_64-linux;
          };
        expected = {
          configurations = [ "installer" ];
          checks = [ ];
        };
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
}
