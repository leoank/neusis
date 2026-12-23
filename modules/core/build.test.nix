# Tests for the lib's module lists and evaluators (_modules.nix, _build.nix) on the fixture
# fleet: the account each role gets, home-manager's wiring, identity, and the outputs and checks
# a consumer gets from declaring `flake.neusis.labs`.
{ self, inputs, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      f = t.fixtures;
      nixos = t.evalMachine "fixture";
      darwin = t.evalMachine "fixture-darwin";

      # the fixture fleet with its lab changed
      fleetWith =
        change:
        t.evalFleet {
          inherit (f) users;
          labs.lab = lib.recursiveUpdate f.lab change;
        };
    in
    {
      tests.core-build = {
        # ---- the account of each role, NixOS

        test-nixos-admin-account = {
          expr =
            let
              u = nixos.users.users.alice;
            in
            {
              description = u.description;
              isNormalUser = u.isNormalUser;
              wheel = builtins.elem "wheel" u.extraGroups;
              shell = lib.getName u.shell;
              passwordFile = u.hashedPasswordFile;
            };
          expected = {
            description = "Alice Fixture";
            isNormalUser = true;
            wheel = true;
            shell = "zsh";
            passwordFile = "/run/agenix/commonInitialHashedPassword";
          };
        };

        test-nixos-regular-has-no-wheel = {
          expr =
            let
              u = nixos.users.users.bob;
            in
            {
              wheel = builtins.elem "wheel" u.extraGroups;
              docker = builtins.elem "docker" u.extraGroups;
            };
          expected = {
            wheel = false;
            docker = true;
          };
        };

        test-nixos-locked-account-cannot-login = {
          expr =
            let
              u = nixos.users.users.carol;
            in
            {
              shell = lib.hasSuffix "/bin/nologin" (toString u.shell);
              hashedPassword = u.hashedPassword;
              hasPasswordFile = u.hashedPasswordFile != null;
              groups = u.extraGroups;
            };
          expected = {
            shell = true;
            hashedPassword = "!";
            hasPasswordFile = false;
            groups = [ "input" ];
          };
        };

        # ---- the account of each role, Darwin

        test-darwin-admin-account-gets-home-dir = {
          expr =
            let
              u = darwin.users.users.alice;
            in
            {
              description = u.description;
              home = u.home;
              shell = lib.getName u.shell;
            };
          expected = {
            description = "Alice Fixture";
            home = "/Users/alice";
            shell = "zsh";
          };
        };

        test-darwin-locked-account-uses-false-shell = {
          expr = toString darwin.users.users.carol.shell;
          expected = "/usr/bin/false";
        };

        # ---- the first password

        test-login-users-need-an-initial-password = {
          expr =
            (fleetWith { secrets.initialHashedPassword = null; })
            .nixosConfigurations.fixture.config.networking.hostName;
          expectedError = {
            type = "ThrownError";
            msg = "has users who can log in, but its lab `lab` has no";
          };
        };

        test-locked-only-needs-no-password = {
          expr =
            (t.evalFleet {
              inherit (f) users;
              labs.lab = f.lab // {
                users.locked = [ "carol" ];
                secrets = null;
              };
            }).nixosConfigurations.fixture.config.networking.hostName;
          expected = "fixture";
        };

        # through agenix-rekey, so `agenix rekey` encrypts it for a new host's key
        test-initial-password-through-agenix-rekey = {
          expr = nixos.age.secrets.commonInitialHashedPassword.rekeyFile;
          expected = f.placeholder;
        };

        # ---- identity

        test-nixos-platform-and-hostname = {
          expr = {
            host = nixos.networking.hostName;
            system = nixos.nixpkgs.hostPlatform.system;
          };
          expected = {
            host = "fixture";
            system = "x86_64-linux";
          };
        };

        test-darwin-identity-and-home-manager = {
          expr = {
            host = darwin.networking.hostName;
            computerName = darwin.networking.computerName;
            primaryUser = darwin.system.primaryUser;
            hmUsers = builtins.attrNames darwin.home-manager.users;
            useUserPackages = darwin.home-manager.useUserPackages;
            aliceHome = darwin.users.users.alice.home;
            failed = t.failedAssertions darwin;
          };
          expected = {
            host = "fixture-darwin";
            computerName = "Fixture Mac";
            primaryUser = "alice";
            hmUsers = [ "alice" ];
            useUserPackages = true;
            aliceHome = "/Users/alice";
            failed = [ ];
          };
        };

        test-darwin-rejects-a-nixpkgs-override = {
          expr =
            (fleetWith { machines.fixture-darwin.nixpkgs = inputs.nixpkgs-unstable; })
            .darwinConfigurations.fixture-darwin.config.networking.hostName;
          expectedError.msg = "which nix-darwin cannot take";
        };

        # The commit a system was built from is the building flake's, not the library's. (The
        # derivation comparison cannot see it: it is null in a tree without a `rev`.)
        test-configuration-revision-is-the-building-flakes = {
          expr = nixos.system.configurationRevision;
          expected = "the-consumers-commit";
        };

        # ---- homes inside a system

        # alice maps a home to these hosts, bob and carol none; the first unit makes the profile
        # and XDG data directories a fresh home lacks (ghost001's bootstrap, 2026-12-11), on NixOS.
        test-homes-follow-the-users = {
          expr =
            lib.mapAttrs
              (_: cfg: {
                users = builtins.attrNames cfg.home-manager.users;
                hello = t.hasPkg "hello" cfg.home-manager.users.alice.home.packages;
                stateVersion = cfg.home-manager.users.alice.home.stateVersion;
                backupExt = cfg.home-manager.backupFileExtension;
                useGlobalPkgs = cfg.home-manager.useGlobalPkgs;
                host = cfg.home-manager.users.alice.neusis.host.name;
                # a module closes over its own flake (ADR-0048)
                specialArgs = lib.any (a: cfg.home-manager.extraSpecialArgs ? ${a}) [
                  "inputs"
                  "outputs"
                ];
              })
              {
                inherit nixos darwin;
              };
          expected =
            lib.mapAttrs
              (_: host: {
                users = [ "alice" ];
                hello = true;
                stateVersion = "25.11";
                backupExt = "bak";
                useGlobalPkgs = false;
                inherit host;
                specialArgs = false;
              })
              {
                nixos = "fixture";
                darwin = "fixture-darwin";
              };
        };

        test-nixos-units-make-a-fresh-home-s-dirs = {
          expr = nixos.systemd.services.home-manager-alice.preStart;
          expected = ''
            mkdir -p /home/alice/.local/state/nix/profiles \
              /home/alice/.local/share
          '';
        };

        test-a-home-may-override-the-state-version = {
          expr =
            (t.evalFleet {
              users = f.users // {
                alice = f.users.alice // {
                  homes.fixture = [ { home.stateVersion = "23.11"; } ];
                };
              };
              labs.lab = f.lab;
            }).nixosConfigurations.fixture.config.home-manager.users.alice.home.stateVersion;
          expected = "23.11";
        };

        test-a-machine-without-homes-wires-nobody = {
          expr =
            (t.evalFleet {
              users = lib.mapAttrs (_: u: removeAttrs u [ "homes" ]) f.users;
              labs.lab = f.lab;
            }).nixosConfigurations.fixture.config.home-manager.users;
          expected = { };
        };

        # ---- the flake's outputs

        test-output-names = {
          expr = lib.mapAttrs (_: builtins.attrNames) {
            inherit (f.fleet) nixosConfigurations darwinConfigurations homeConfigurations;
          };
          expected = {
            nixosConfigurations = [ "fixture" ];
            darwinConfigurations = [ "fixture-darwin" ];
            homeConfigurations = [
              "alice@fixture"
              "alice@fixture-darwin"
            ];
          };
        };

        # A machine whose system is someone else's gets home configurations and no system.
        test-a-homes-machine-gets-only-homes = {
          expr =
            let
              fleet = fleetWith { machines.fixture.manage = "homes"; };
            in
            {
              nixos = builtins.attrNames fleet.nixosConfigurations;
              homes = builtins.attrNames fleet.homeConfigurations;
            };
          expected = {
            nixos = [ ];
            homes = [
              "alice@fixture"
              "alice@fixture-darwin"
            ];
          };
        };

        test-standalone-homes-get-identity = {
          expr =
            let
              linux = f.fleet.homeConfigurations."alice@fixture".config;
              mac = f.fleet.homeConfigurations."alice@fixture-darwin".config;
            in
            {
              linuxHome = linux.home.homeDirectory;
              macHome = mac.home.homeDirectory;
              user = mac.home.username;
              stateVersion = linux.home.stateVersion;
              hasHello = t.hasPkg "hello" linux.home.packages;
              host = linux.neusis.host.name;
            };
          expected = {
            linuxHome = "/home/alice";
            macHome = "/Users/alice";
            user = "alice";
            stateVersion = "25.11";
            hasHello = true;
            host = "fixture";
          };
        };

        # Each is a check on its platform, but for a machine left out of CI.
        test-checks-follow-the-machines = {
          expr =
            let
              names = fleet: lib.mapAttrs (_: builtins.attrNames) fleet.checks;
            in
            {
              all = names f.fleet;
              withoutMac =
                (names (fleetWith {
                  machines.fixture-darwin.ci = false;
                })).aarch64-darwin;
            };
          expected = {
            all = {
              x86_64-linux = [
                "home-alice@fixture"
                "nixos-fixture"
              ];
              aarch64-linux = [ ];
              aarch64-darwin = [
                "darwin-fixture-darwin"
                "home-alice@fixture-darwin"
              ];
            };
            withoutMac = [ ];
          };
        };

        # Nothing is built from labs that contradict themselves.
        test-problems-stop-the-outputs = {
          expr =
            builtins.attrNames
              (fleetWith { machines.fixture.deployGroup = "nowhere"; }).nixosConfigurations;
          expectedError.msg = "machine `fixture` follows the deploy group `nowhere`, which the lab does not have";
        };
      };
    };
}
