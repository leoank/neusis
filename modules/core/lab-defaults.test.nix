# What a machine and a home get from their lab by enabling a capability (ADR-0045): the lab's
# tailnets as tailscale profiles, its builders, its update branch, signers and alerts, each with
# its secrets declared. The fixture machines are built by the lib, so the lab reaches the modules
# the way it does a real one's.
{ ... }:
{
  tests =
    { t, lib, ... }:
    let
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

      fleetWith = fleetFrom { url = "https://github.com/example/fleet.git"; };
      fleetFrom =
        repo: machines:
        t.eval.fleet {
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
                inherit repo signers;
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
            machines.gpu1 = {
              system = "aarch64-linux";
              manage = "homes";
              inherit (f) hostPubkey;
              builder = {
                hostName = "gpu1.example.internal";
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

      # A lab's data gives a machine nothing it has not enabled: of all those files, only the
      # password its accounts start with.
      test-a-lab-gives-no-secret-unasked = {
        expr =
          lib.attrNames
            (t.eval.fleet {
              inherit (f) users;
              labs.lab = lib.recursiveUpdate f.lab {
                notify.environmentFile = /secrets/notify.age;
                builds.keyFile = /secrets/build-key.age;
                tailnets.work = tailnet "work";
              };
            }).nixosConfigurations.fixture.config.age.secrets;
        expected = [ "commonInitialHashedPassword" ];
      };

      # Two files of one name would be one secret, and one tailnet joined with the other's key.
      test-tailnet-secrets-have-names-of-their-own = {
        expr =
          t.failedAssertions
            (t.eval.fleet {
              inherit (f) users;
              labs.lab = lib.recursiveUpdate f.lab {
                tailnets = {
                  home = tailnet "home" // {
                    default = true;
                    authKeyFile = /secrets/home/tsAuthKey.age;
                  };
                  work = tailnet "work" // {
                    authKeyFile = /secrets/work/tsAuthKey.age;
                  };
                };
                machines.fixture.module = {
                  imports = [ f.lab.machines.fixture.module ];
                  neusis.tailscale.enable = true;
                };
              };
            }).nixosConfigurations.fixture.config;
        expected = [
          "neusis.tailscale: the lab's tailnets have 2 secrets called `tsAuthKey`: /secrets/home/tsAuthKey.age, /secrets/work/tsAuthKey.age. A secret goes by its file's name, so give each a name of its own"
        ];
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
                branch = "deploy/lab/stable";
                pollPeriod = 120;
              };
              darwin = {
                branch = "deploy/lab/canary";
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
          nixos = map (b: b.hostName) (t.builds.seeded nixos);
          darwin = map (b: b.hostName) (t.builds.seeded darwin);
          keys = lib.unique (map (b: b.sshKey) (t.builds.seeded darwin));
          file = darwin.nix.settings.builders;
          pinned = builtins.attrNames darwin.programs.ssh.knownHosts;
          lets-in = map baseNameOf nixos.neusis.builds.server.authorizedKeyFiles;
        };
        expected = {
          nixos = [ "fixture-darwin" ];
          darwin = [
            "gpu1.example.internal"
            "fixture"
          ];
          keys = [ "/etc/nix/remote-build-key" ];
          file = "@/etc/nix/builders";
          pinned = [
            "fixture"
            "gpu1.example.internal"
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
            url
            signers
            ;
        };
        expected = {
          configName = "alice@server";
          url = "https://github.com/example/fleet.git";
          inherit signers;
        };
      };

      # A private repository: the lab's key is a secret of every machine that updates itself, and
      # both comin and the switch check read with it. (A standalone home's: auto-update/home.test.nix.)
      test-a-private-repository-is-read-with-the-labs-key = {
        expr =
          let
            private = fleetFrom {
              url = "ssh://git@github.com/example/fleet.git";
              deployKeyFile = /secrets/fleet-read.age;
            } { };
            of = cfg: {
              secret = (secretFiles cfg).fleetDeployKey;
              key = (lib.head cfg.services.comin.remotes).auth.ssh_deploy_key_path;
              hosts = lib.hasInfix "github.com ssh-ed25519 " cfg.neusis.auto-update.knownHosts;
            };
          in
          {
            nixos = of private.nixosConfigurations.fixture.config;
            darwin = of private.darwinConfigurations.fixture-darwin.config;
          };
        expected = lib.genAttrs [ "nixos" "darwin" ] (_: {
          secret = "fleet-read.age";
          key = "/run/agenix/fleetDeployKey";
          hosts = true;
        });
      };
    };
}
