# Tests for {nixos,darwin}Modules.auto-update (agnosticModules/auto-update.nix):
# the options become one comin remote on the right branch, signed heads
# only, the deploy hook installed, and comin's binary from its own flake.
# On Darwin a check also builds the hook with its Homebrew branch (so
# shellcheck sees it); the Linux hook is built and run by vm-auto-update.
{ self, inputs, ... }:
{
  perSystem =
    { lib, pkgs, ... }:
    let
      t = self.neusis.lib.tests;

      settings = {
        enable = true;
        url = "https://example.com/repo.git";
        branch = "deploy/canary";
        pollPeriod = 30;
        signers = [
          {
            principal = "alice@example.com";
            key = "ssh-ed25519 AAAA1";
          }
        ];
      };

      nixos =
        extra:
        t.evalNixos {
          modules = [
            inputs.comin.nixosModules.comin
            self.nixosModules.auto-update
            {
              networking.hostName = "fixture";
              neusis.services.auto-update = settings;
            }
            extra
          ];
        };

      darwin =
        extra:
        t.evalDarwin {
          modules = [
            inputs.comin.darwinModules.comin
            self.darwinModules.auto-update
            {
              networking.hostName = "fixture-darwin";
              neusis.services.auto-update = settings;
            }
            extra
          ];
        };

      summary = cfg: {
        inherit (cfg.services.comin) enable;
        remotes = map (r: {
          inherit (r) name url;
          branch = r.branches.main.name;
          operation = r.branches.main.operation;
          period = r.poller.period;
        }) cfg.services.comin.remotes;
        signersChecked = cfg.services.comin.sshAllowedSignersPath != null;
        buildTimeout = cfg.services.comin.buildTimeout;
        hook = lib.hasSuffix "/bin/neusis-auto-update-hook" cfg.services.comin.postDeploymentCommand;
        version = lib.getVersion cfg.services.comin.package;
        warnings = cfg.warnings;
        failed = t.failedAssertions cfg;
      };

      expected = {
        enable = true;
        remotes = [
          {
            name = "origin";
            url = "https://example.com/repo.git";
            branch = "deploy/canary";
            operation = "switch";
            period = 30;
          }
        ];
        signersChecked = true;
        # an hour, not comin's 30 minutes
        buildTimeout = 3600;
        hook = true;
        version = "0.14.0";
        warnings = [ ];
        failed = [ ];
      };
    in
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        auto-update-hook-darwin =
          let
            cfg = darwin {
              homebrew.enable = true;
              neusis.services.auto-update.notify = {
                environmentFile = "/run/agenix/autoUpdateNotify";
                emailFrom = "bot@example.com";
                emailTo = [ "alice@example.com" ];
              };
            };
          in
          pkgs.runCommand "auto-update-hook-darwin" { } ''
            test -x ${cfg.services.comin.postDeploymentCommand}
            touch $out
          '';
      };

      tests.agnostic-auto-update = {
        test-nixos-comin-follows-the-branch = {
          expr = summary (nixos { }) // {
            unit = (nixos { }).systemd.services ? comin;
            # the testing branch is deployed without a boot entry
            testing = (builtins.head (nixos { }).services.comin.remotes).branches.testing.operation;
          };
          expected = expected // {
            unit = true;
            testing = "test";
          };
        };

        # comin 0.15's defaults: retry for ever, and a socket group Darwin lacks.
        test-comin-one-try-and-a-socket-group-that-exists = {
          expr = map (c: [ c.services.comin.buildAttemptsLimit c.services.comin.grpc.unix_socket_group ]) [
            (nixos { })
            (darwin { })
          ];
          expected = [
            [ 1 "users" ]
            [ 1 "admin" ]
          ];
        };

        test-build-timeout-reaches-comin = {
          expr = (nixos { neusis.services.auto-update.buildTimeout = 7200; }).services.comin.buildTimeout;
          expected = 7200;
        };

        test-darwin-comin-follows-the-branch = {
          expr = summary (darwin { }) // {
            daemon = (darwin { }).launchd.daemons ? comin;
            # darwin has no `test`: activate-system re-applied the profile's system
            testing = (builtins.head (darwin { }).services.comin.remotes).branches.testing.operation;
          };
          expected = expected // {
            daemon = true;
            testing = "switch";
          };
        };

        # A plist change unloads comin mid-activation; with its process group
        # abandoned the activation survives to load the new plist (see the
        # module comment). grep is on PATH for activate-user.
        test-darwin-comin-survives-its-own-reload = {
          expr =
            let
              sc = (darwin { }).launchd.daemons.comin.serviceConfig;
              path = lib.splitString ":" sc.EnvironmentVariables.PATH;
            in
            {
              abandon = sc.AbandonProcessGroup;
              grep = lib.any (p: lib.hasInfix "gnugrep" p) path;
              git = lib.any (p: lib.hasInfix "-git-" p) path;
              keepAlive = sc.KeepAlive;
            };
          expected = {
            abandon = true;
            grep = true;
            git = true;
            keepAlive = true;
          };
        };

        # ADR-0022: with darwin.signing the daemon starts a copy of comin's real binary (behind
        # its nixpkgs wrapper) signed with a fixed identity, itself, with the wrapper's
        # environment: macOS judges a grant on the program launchd starts. comin registers
        # that binary with the machine's signing job (ADR-0033, agnosticModules/signing.nix),
        # which signs each comin build and reloads comin, so App Management granted to the
        # copy once survives comin updates.
        test-darwin-signing-runs-a-signed-comin =
          let
            cfg = darwin {
              neusis.services.auto-update.darwin.signing.enable = true;
              neusis.signing = {
                keyFile = "/run/agenix/neusisCodesignSystem";
                certFile = ../_fixtures/placeholder.age;
              };
            };
            binary = builtins.unsafeDiscardStringContext "${inputs.comin.packages.aarch64-darwin.comin}/bin/.comin-wrapped";
            sc = cfg.launchd.daemons.comin.serviceConfig;
            env = sc.EnvironmentVariables;
            registered = cfg.neusis.signing.programs.comin;
          in
          {
            expr = {
              # started directly, not through /bin/sh or a wrapper
              program = builtins.head sc.ProgramArguments;
              args = lib.drop 1 (lib.take 3 sc.ProgramArguments);
              command = cfg.launchd.daemons.comin.command;
              # the wrapper's git config and git on PATH
              gitConfig = lib.hasSuffix "-comin-git.config" env.GIT_CONFIG_SYSTEM;
              gitOnPath = lib.hasInfix "-git-" env.PATH;
              namesBuild = builtins.unsafeDiscardStringContext env.NEUSIS_COMIN_BUILD == binary;
              signsBinary = builtins.unsafeDiscardStringContext registered.program == binary;
              inherit (registered) identifier restart;
              signJob = cfg.launchd.daemons ? neusis-sign;
              failed = t.failedAssertions cfg;
            };
            expected = {
              program = "/Library/Application Support/neusis/signed/dev.leoank.comin/comin";
              args = [
                "run"
                "--config"
              ];
              command = "";
              gitConfig = true;
              gitOnPath = true;
              namesBuild = true;
              signsBinary = true;
              identifier = "dev.leoank.comin";
              restart = [ "com.github.nlewo.comin" ];
              signJob = true;
              failed = [ ];
            };
          };

        test-darwin-unsigned-comin-by-default = {
          expr = {
            version = lib.getVersion (darwin { }).services.comin.package;
            sign = (darwin { }).launchd.daemons ? neusis-sign;
            # comin's module's own command, through /bin/sh
            command = lib.hasSuffix "/bin/comin" (
              lib.head (lib.splitString " " (darwin { }).launchd.daemons.comin.command)
            );
          };
          expected = {
            version = "0.14.0";
            sign = false;
            command = true;
          };
        };

        # comin switches into a profile of its own and nix-darwin activates profiles/system at
        # boot: every activation points that profile at what it activates, first (after the
        # switch check), with an EXIT trap pointing it back if the activation fails, unless it
        # is a dry run (rogue, 2026-12-08; EXP-20261221-dwc865). Not in postActivation, where a
        # reload of activate-system raced it (2026-12-21). Not on NixOS.
        test-darwin-activation-keeps-the-boot-profile = {
          expr =
            let
              pre = (darwin { }).system.activationScripts.preActivation.text;
              post = (darwin { }).system.activationScripts.postActivation.text;
              withCheck = (darwin { neusis.services.auto-update.url = lib.mkForce "https://github.com/o/r.git"; }).system.activationScripts.preActivation.text;
            in
            {
              sets = lib.hasInfix ''nix-env -p /nix/var/nix/profiles/system --set "$neusisActivating"'' pre;
              pointsBack = lib.hasInfix ''nix-env -p /nix/var/nix/profiles/system --set "$neusisBootWas"'' pre && lib.hasInfix "trap neusisBootBack EXIT" pre;
              onFailureOnly = lib.hasInfix ''if [ "$neusisRc" -ne 0 ]'' pre;
              dryRun = lib.hasInfix ''if [ -z "''${DRY_RUN:-}" ]'' pre;
              notInPost = lib.hasInfix "nix-env -p /nix/var/nix/profiles/system" post;
              afterSwitchCheck =
                let
                  parts = lib.splitString "neusis-auto-update-switch-check" withCheck;
                in
                lib.length parts > 1 && lib.hasInfix "nix-env -p /nix/var/nix/profiles/system" (lib.last parts);
              nixos = (nixos { }).system ? activationScripts && lib.hasInfix "nix-env -p /nix/var/nix/profiles/system --set" (
                lib.concatMapStrings (a: a.text or "") (lib.attrValues (nixos { }).system.activationScripts)
              );
            };
          expected = {
            sets = true;
            pointsBack = true;
            onFailureOnly = true;
            dryRun = true;
            notInPost = false;
            afterSwitchCheck = true;
            nixos = false;
          };
        };

        # The hook's Homebrew delta reads `homebrew.brewPrefix` and the
        # primary user; instantiating it proves those resolve.
        test-darwin-hook-with-homebrew = {
          expr =
            (summary (darwin {
              homebrew.enable = true;
            })).hook;
          expected = true;
        };

        test-notifications-instantiate = {
          expr =
            (summary (nixos {
              neusis.services.auto-update.notify = {
                environmentFile = "/run/agenix/autoUpdateNotify";
                emailFrom = "bot@example.com";
                emailTo = [ "alice@example.com" ];
              };
            })).hook;
          expected = true;
        };

        test-no-signers-warns-and-skips-the-check = {
          expr =
            let
              cfg = nixos { neusis.services.auto-update.signers = lib.mkForce [ ]; };
            in
            {
              signersChecked = cfg.services.comin.sshAllowedSignersPath != null;
              warned = lib.length cfg.warnings;
            };
          expected = {
            signersChecked = false;
            warned = 1;
          };
        };

        # A GitHub url gets the switch check: a pre-switch check on NixOS,
        # the first preActivation step on darwin. Other remotes get none.
        test-switch-check-on-github = {
          expr =
            let
              github.neusis.services.auto-update.url = lib.mkForce "https://github.com/o/r.git";
              n = nixos github;
              d = darwin github;
              check = lib.hasInfix "neusis-auto-update-switch-check";
            in
            {
              nixos = check (n.system.preSwitchChecks.neusis-auto-update or "");
              darwin =
                lib.hasPrefix "/nix/store/" d.system.activationScripts.preActivation.text
                && check (lib.head (lib.splitString "\n" d.system.activationScripts.preActivation.text));
              nixosOtherRemote = (nixos { }).system.preSwitchChecks ? neusis-auto-update;
              darwinOtherRemote = check (darwin { }).system.activationScripts.preActivation.text;
            };
          expected = {
            nixos = true;
            darwin = true;
            nixosOtherRemote = false;
            darwinOtherRemote = false;
          };
        };

        # Without comin's module the module still evaluates (the docs site
        # loads every darwinModule together, comin not among them), and
        # enabling it names the missing import.
        test-without-comin = {
          expr =
            let
              bare =
                extra:
                t.evalDarwin {
                  modules = [
                    self.darwinModules.auto-update
                    { networking.hostName = "fixture-darwin"; }
                    extra
                  ];
                };
            in
            {
              disabled = t.failedAssertions (bare { });
              enabled = t.failedAssertions (bare { neusis.services.auto-update = settings; });
            };
          expected = {
            disabled = [ ];
            enabled = [
              "neusis.services.auto-update needs comin's module: import inputs.comin.darwinModules.comin next to it."
            ];
          };
        };

        test-disabled-leaves-comin-off = {
          expr = (nixos { neusis.services.auto-update.enable = lib.mkForce false; }).services.comin.enable;
          expected = false;
        };
      };
    };
}
