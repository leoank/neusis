# What a machine and a home get from their lab by enabling a capability (ADR-0045): the lab's
# tailnets as tailscale profiles, its builders, its update branch, signers and alerts, each with
# its secrets declared. The fixture machines are built by the lib, so the lab reaches the modules
# the way it does a real one's.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      f = t.fixtures;

      signers = [
        {
          principal = "alice@example.com";
          key = "ssh-ed25519 AAAA1";
        }
      ];
      tailnet = n: {
        authKeyFile = /secrets + "/${n}TsAuthKey.age";
        clientIdFile = /secrets + "/${n}DeviceTsClientId.age";
        clientSecretFile = /secrets + "/${n}DeviceTsClientSecret.age";
      };
      everything =
        extra:
        { ... }:
        {
          imports = [ extra ];
          neusis = {
            tailscale.enable = true;
            auto-update.enable = true;
            builds.server.enable = true;
            builds.client = {
              enable = true;
              runtimeFile = "/etc/nix/builders";
            };
          };
        };

      fleetWith =
        machines:
        t.evalFleet {
          users.alice = f.users.alice // {
            homes = f.users.alice.homes // {
              server = [
                {
                  neusis.auto-update = {
                    enable = true;
                    branch = "deploy/canary";
                  };
                }
              ];
            };
          };
          labs.lab =
            lib.recursiveUpdate
              (
                f.lab
                // {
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
                }
              )
              {
                repo.url = "https://github.com/example/fleet.git";
                inherit signers;
                deployGroups = {
                  canary = { };
                  stable = {
                    after = "canary";
                    soakHours = 24;
                    pollPeriod = 120;
                  };
                };
                notify = {
                  environmentFile = /secrets/notify.age;
                  emailFrom = "bot@example.com";
                  emailTo = [ "alice@example.com" ];
                };
                builds = {
                  keyFile = /secrets/build-key.age;
                  publicKeyFile = f.placeholder;
                  from = [
                    "lab"
                    "other"
                  ];
                };
                tailnets = {
                  home = tailnet "home" // {
                    default = true;
                    acceptRoutes = true;
                  };
                  work = tailnet "work" // {
                    org = "work.github";
                  };
                };
                machines = lib.recursiveUpdate {
                  fixture = {
                    deployGroup = "stable";
                    builder.order = 3;
                    module = everything f.lab.machines.fixture.module;
                  };
                  fixture-darwin = {
                    deployGroup = "canary";
                    builder.order = 1;
                    module = everything f.lab.machines.fixture-darwin.module;
                  };
                  server = {
                    manage = "homes";
                    inherit (f) hostPubkey;
                  };
                } machines;
              };
          labs.other = {
            homeStateVersion = "25.11";
            machines.spark = {
              system = "aarch64-linux";
              manage = "homes";
              inherit (f) hostPubkey;
              builder = {
                hostName = "spark.example.internal";
                order = 2;
                clients = [ "fixture-darwin" ];
              };
            };
          };
        };
      fleet = fleetWith { };
      nixos = fleet.nixosConfigurations.fixture.config;
      darwin = fleet.darwinConfigurations.fixture-darwin.config;
      secretFiles = cfg: lib.mapAttrs (_: s: baseNameOf s.rekeyFile) cfg.age.secrets;
    in
    {
      tests.core-lab-defaults = {
        test-tailnets-are-profiles-with-their-secrets = {
          expr = {
            default = darwin.neusis.tailscale.defaultProfile;
            profiles = lib.mapAttrs (_: p: {
              inherit (p)
                authKeyFile
                hostName
                forceHostName
                tailnetOrg
                clientIdFile
                disableKeyExpiry
                acceptRoutes
                ;
            }) darwin.neusis.tailscale.profiles;
            failed = t.failedAssertions darwin;
          };
          expected = {
            default = "home";
            profiles = {
              home = {
                authKeyFile = "/run/agenix/homeTsAuthKey";
                hostName = "fixture-darwin";
                forceHostName = true;
                tailnetOrg = "-";
                clientIdFile = "/run/agenix/homeDeviceTsClientId";
                disableKeyExpiry = true;
                acceptRoutes = true;
              };
              work = {
                authKeyFile = "/run/agenix/workTsAuthKey";
                hostName = "fixture-darwin";
                forceHostName = true;
                tailnetOrg = "work.github";
                clientIdFile = "/run/agenix/workDeviceTsClientId";
                disableKeyExpiry = true;
                acceptRoutes = false;
              };
            };
            failed = [ ];
          };
        };

        test-a-machine-may-prefer-another-tailnet = {
          expr =
            (fleetWith {
              fixture.module = everything {
                imports = [ f.lab.machines.fixture.module ];
                neusis.tailscale.defaultProfile = "work";
              };
            }).nixosConfigurations.fixture.config.neusis.tailscale.defaultProfile;
          expected = "work";
        };

        # every secret the lab names, under its file's name, and nothing else
        test-secrets-come-from-the-labs-files = {
          expr = secretFiles nixos;
          expected = {
            autoUpdateNotify = "notify.age";
            commonInitialHashedPassword = "placeholder.age";
            homeDeviceTsClientId = "homeDeviceTsClientId.age";
            homeDeviceTsClientSecret = "homeDeviceTsClientSecret.age";
            homeTsAuthKey = "homeTsAuthKey.age";
            remoteBuildKey = "build-key.age";
            workDeviceTsClientId = "workDeviceTsClientId.age";
            workDeviceTsClientSecret = "workDeviceTsClientSecret.age";
            workTsAuthKey = "workTsAuthKey.age";
          };
        };

        test-updates-follow-the-deploy-group = {
          expr =
            lib.mapAttrs
              (_: cfg: {
                inherit (cfg.neusis.auto-update)
                  url
                  branch
                  pollPeriod
                  signers
                  ;
                inherit (cfg.neusis.auto-update.notify)
                  environmentFile
                  emailFrom
                  emailTo
                  onSuccess
                  ;
              })
              {
                inherit nixos darwin;
              };
          expected =
            lib.mapAttrs
              (
                _: group:
                group
                // {
                  url = "https://github.com/example/fleet.git";
                  inherit signers;
                  environmentFile = "/run/agenix/autoUpdateNotify";
                  emailFrom = "bot@example.com";
                  emailTo = [ "alice@example.com" ];
                  # ntfy only, so off unless the lab asks
                  onSuccess = false;
                }
              )
              {
                nixos = {
                  branch = "deploy/stable";
                  pollPeriod = 120;
                };
                darwin = {
                  branch = "deploy/canary";
                  pollPeriod = 60;
                };
              };
        };

        # comin's daemon lacks App Management on macOS, so the check that needs it is off
        test-app-management-check-is-off-under-comin = {
          expr = darwin.home-manager.users.alice.targets.darwin.copyApps.enableChecks;
          expected = false;
        };

        # A machine adds signers of its own; the lab's stay.
        test-a-machine-adds-signers = {
          expr =
            map (s: s.principal)
              (fleetWith {
                fixture.module = everything {
                  imports = [ f.lab.machines.fixture.module ];
                  neusis.auto-update.signers = [
                    {
                      principal = "bob@example.com";
                      key = "ssh-ed25519 AAAA2";
                    }
                  ];
                };
              }).nixosConfigurations.fixture.config.neusis.auto-update.signers;
          expected = [
            "alice@example.com"
            "bob@example.com"
          ];
        };

        test-a-machine-can-poll-faster = {
          expr =
            (fleetWith {
              fixture.module = everything {
                imports = [ f.lab.machines.fixture.module ];
                neusis.auto-update.pollPeriod = 10;
              };
            }).nixosConfigurations.fixture.config.neusis.auto-update.pollPeriod;
          expected = 10;
        };

        test-a-machine-in-no-group-has-no-branch = {
          expr =
            (fleetWith { fixture.deployGroup = null; })
            .nixosConfigurations.fixture.config.neusis.auto-update.branch;
          expectedError.msg = "`fixture` is in no deploy group of a lab";
        };

        # The builders of the labs in `builds.from`, without the machine itself and those that
        # name other clients, reached with the lab's key and letting its public half in.
        test-builders-across-labs = {
          expr = {
            nixos = map (b: b.hostName) (t.seededBuilders nixos);
            darwin = map (b: b.hostName) (t.seededBuilders darwin);
            keys = lib.unique (map (b: b.sshKey) (t.seededBuilders darwin));
            file = darwin.nix.settings.builders;
            pinned = builtins.attrNames darwin.programs.ssh.knownHosts;
            lets-in = map baseNameOf nixos.neusis.builds.server.authorizedKeyFiles;
          };
          expected = {
            nixos = [ "fixture-darwin" ];
            darwin = [
              "spark.example.internal"
              "fixture"
            ];
            keys = [ "/etc/nix/remote-build-key" ];
            file = "@/etc/nix/builders";
            pinned = [
              "fixture"
              "spark.example.internal"
            ];
            lets-in = [ "placeholder.age" ];
          };
        };

        # A standalone home of a machine whose system is someone else's updates from the same
        # repository, trusting the same signers.
        test-a-standalone-home-updates-from-the-lab = {
          expr = {
            inherit (fleet.homeConfigurations."alice@server".config.neusis.auto-update)
              configName
              flake
              url
              signers
              ;
          };
          expected = {
            configName = "alice@server";
            flake = "github:example/fleet";
            url = "https://github.com/example/fleet.git";
            inherit signers;
          };
        };
      };
    };
}
