# Tests for {nixos,darwin}Modules.auto-update (auto-update/auto-update.nix):
# the options become one comin remote on the right branch, signed heads
# only, the deploy hook installed, and comin's binary from its own flake.
# On Darwin a check also builds the hook with its Homebrew branch (so
# shellcheck sees it); the Linux hook is built and run by vm-auto-update.
{ self, inputs, ... }:
{
  tests =
    { t, lib, ... }:
    let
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
        t.eval.nixos {
          modules = [
            self.nixosModules.auto-update
            {
              networking.hostName = "fixture";
              neusis.auto-update = settings;
            }
            extra
          ];
        };

      darwin =
        extra:
        t.eval.darwin {
          modules = [
            self.darwinModules.auto-update
            {
              networking.hostName = "fixture-darwin";
              neusis.auto-update = settings;
            }
            extra
          ];
        };

      # as most cases need them: whole systems, so evaluated once
      nixosBase = nixos { };
      darwinBase = darwin { };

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
        hook =
          cfg.services.comin.postDeploymentCommand == "/etc/neusis/auto-update-hook"
          && lib.hasSuffix "/bin/neusis-auto-update-hook" cfg.environment.etc."neusis/auto-update-hook".source;
        version = lib.getVersion cfg.services.comin.package;
        commands = map (n: t.hasPkg n cfg.environment.systemPackages) [
          "neusis"
          "neusis-update"
        ];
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
        commands = [
          true
          true
        ];
        warnings = [ ];
        failed = [ ];
      };
    in
    {
      test-nixos-comin-follows-the-branch = {
        expr = summary nixosBase // {
          unit = nixosBase.systemd.services ? comin;
          # the testing branch is deployed without a boot entry
          testing = (builtins.head nixosBase.services.comin.remotes).branches.testing.operation;
        };
        expected = expected // {
          unit = true;
          testing = "test";
        };
      };

      # comin 0.15's defaults: retry for ever, and a socket group Darwin lacks.
      test-comin-one-try-and-a-socket-group-that-exists = {
        expr =
          map
            (c: [
              c.services.comin.buildAttemptsLimit
              c.services.comin.grpc.unix_socket_group
            ])
            [
              nixosBase
              darwinBase
            ];
        expected = [
          [
            1
            "users"
          ]
          [
            1
            "admin"
          ]
        ];
      };

      test-build-timeout-reaches-comin = {
        expr = (nixos { neusis.auto-update.buildTimeout = 7200; }).services.comin.buildTimeout;
        expected = 7200;
      };

      test-darwin-comin-follows-the-branch = {
        expr = summary darwinBase // {
          daemon = darwinBase.launchd.daemons ? comin;
          # darwin has no `test`: activate-system re-applied the profile's system
          testing = (builtins.head darwinBase.services.comin.remotes).branches.testing.operation;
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
            sc = darwinBase.launchd.daemons.comin.serviceConfig;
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
      # that binary with the machine's signing job (ADR-0033, signing/system.nix),
      # which signs each comin build and reloads comin, so App Management granted to the
      # copy once survives comin updates.
      test-darwin-signing-runs-a-signed-comin =
        let
          cfg = darwin {
            neusis.auto-update.darwin.signing.enable = true;
            neusis.signing = {
              keyFile = "/run/agenix/neusisCodesignSystem";
              certFile = ../testing/_fixtures/placeholder.age;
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
            program = "/Library/Application Support/neusis/signed/org.neusis.comin/comin";
            args = [
              "run"
              "--config"
            ];
            command = "";
            gitConfig = true;
            gitOnPath = true;
            namesBuild = true;
            signsBinary = true;
            identifier = "org.neusis.comin";
            restart = [ "com.github.nlewo.comin" ];
            signJob = true;
            failed = [ ];
          };
        };

      test-darwin-unsigned-comin-by-default = {
        expr = {
          version = lib.getVersion darwinBase.services.comin.package;
          sign = darwinBase.launchd.daemons ? neusis-sign;
          # comin's module's own command, through /bin/sh
          command = lib.hasSuffix "/bin/comin" (
            lib.head (lib.splitString " " darwinBase.launchd.daemons.comin.command)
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
      # is a dry run (mac1, 2026-12-08; EXP-20261221-dwc865). Not in postActivation, where a
      # reload of activate-system raced it (2026-12-21). Not on NixOS.
      test-darwin-activation-keeps-the-boot-profile = {
        expr =
          let
            pre = darwinBase.system.activationScripts.preActivation.text;
            post = darwinBase.system.activationScripts.postActivation.text;
            withCheck = darwinBase.system.activationScripts.preActivation.text;
          in
          {
            sets = lib.hasInfix ''nix-env -p /nix/var/nix/profiles/system --set "$neusisActivating"'' pre;
            pointsBack =
              lib.hasInfix ''nix-env -p /nix/var/nix/profiles/system --set "$neusisBootWas"'' pre
              && lib.hasInfix "trap neusisBootBack EXIT" pre;
            onFailureOnly = lib.hasInfix ''if [ "$neusisRc" -ne 0 ]'' pre;
            dryRun = lib.hasInfix ''if [ -z "''${DRY_RUN:-}" ]'' pre;
            notInPost = lib.hasInfix "nix-env -p /nix/var/nix/profiles/system" post;
            afterSwitchCheck =
              let
                parts = lib.splitString "neusis-auto-update-switch-check" withCheck;
              in
              lib.length parts > 1 && lib.hasInfix "nix-env -p /nix/var/nix/profiles/system" (lib.last parts);
            nixos =
              nixosBase.system ? activationScripts
              && lib.hasInfix "nix-env -p /nix/var/nix/profiles/system --set" (
                lib.concatMapStrings (a: a.text or "") (lib.attrValues nixosBase.system.activationScripts)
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

      # launchd restarts a daemon whose plist changed, and comin then takes the deploy it was in for
      # failed and runs no hook (a Mac, 2026-12-25). So another hook must leave comin's plist as it is.
      test-darwin-another-hook-does-not-restart-comin =
        let
          other = darwin { neusis.auto-update.logFile = "/var/log/elsewhere.jsonl"; };
          hook = cfg: toString cfg.environment.etc."neusis/auto-update-hook".source;
          daemon = cfg: builtins.toJSON cfg.launchd.daemons.comin.serviceConfig;
        in
        {
          expr = {
            hookChanged = hook other != hook darwinBase;
            daemonChanged = daemon other != daemon darwinBase;
          };
          expected = {
            hookChanged = true;
            daemonChanged = false;
          };
        };

      # The activation goes on when it restarts the comin that runs it (run-neusis-outlive-comin).
      test-darwin-activation-outlives-comin = {
        expr = lib.hasInfix "NEUSIS_COMIN_LOG=/var/log/comin.log\n" darwinBase.system.activationScripts.preActivation.text;
        expected = true;
      };

      # On a Mac the switch that changes the repository is noticed before launchd starts the new comin
      # and acted on after; NixOS's is in vm-auto-update.
      test-darwin-starts-afresh-in-another-repository = {
        expr =
          let
            pre = darwinBase.system.activationScripts.preActivation.text;
            post = darwinBase.system.activationScripts.postActivation.text;
          in
          {
            notices = lib.hasInfix "/bin/neusis-comin-moved moved /var/lib/comin https://example.com/repo.git; then" pre;
            forgets =
              lib.hasInfix "if [ -e /var/lib/comin/moved ]; then" post
              && lib.hasInfix "store.json.before-move" post;
          };
        expected = {
          notices = true;
          forgets = true;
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
            neusis.auto-update.notify = {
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
            cfg = nixos { neusis.auto-update.signers = lib.mkForce [ ]; };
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

      # The switch check: a pre-switch check on NixOS, the first preActivation step on darwin.
      test-switch-check = {
        expr =
          let
            check = lib.hasInfix "neusis-auto-update-switch-check";
            pre = darwinBase.system.activationScripts.preActivation.text;
          in
          {
            nixos = check nixosBase.system.preSwitchChecks.neusis-auto-update;
            darwin = lib.hasPrefix "/nix/store/" pre && check (lib.head (lib.splitString "\n" pre));
          };
        expected = {
          nixos = true;
          darwin = true;
        };
      };

      # A private repository is read by comin with an ssh key and the host keys it is given; a
      # public one with neither.
      test-private-repository = {
        expr =
          let
            auth = cfg: (lib.head cfg.services.comin.remotes).auth;
            private = auth (nixos {
              neusis.auto-update = {
                url = lib.mkForce "git@example.com:o/r.git";
                deployKeyFile = "/run/agenix/fleetDeployKey";
                knownHosts = "example.com ssh-ed25519 AAAA";
              };
            });
          in
          {
            key = private.ssh_deploy_key_path;
            # comin's own default is `comin`, whatever the url says
            user = private.username;
            hosts = lib.hasSuffix "-neusis-known-hosts" private.ssh_known_hosts_path;
            public = (auth nixosBase).ssh_deploy_key_path;
          };
        expected = {
          key = "/run/agenix/fleetDeployKey";
          user = "git";
          hosts = true;
          public = "";
        };
      };

      # The module brings comin's own module for the platform: imported alone it evaluates,
      # and enabled it has the service.
      test-brings-comin-itself = {
        expr =
          let
            alone =
              extra:
              t.eval.darwin {
                modules = [
                  self.darwinModules.auto-update
                  { networking.hostName = "fixture-darwin"; }
                  extra
                ];
              };
          in
          {
            disabled = (alone { }).services.comin.enable;
            enabled = (alone { neusis.auto-update = settings; }).services.comin.enable;
          };
        expected = {
          disabled = false;
          enabled = true;
        };
      };

      test-disabled-leaves-comin-off = {
        expr = (nixos { neusis.auto-update.enable = lib.mkForce false; }).services.comin.enable;
        expected = false;
      };
    };

  perSystem =
    { lib, pkgs, ... }:
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
        run-auto-update-hook =
          let
            cfg = self.neusis.lib.tests.eval.darwin {
              modules = [
                self.darwinModules.auto-update
                {
                  homebrew.enable = true;
                  neusis.auto-update.notify = {
                    environmentFile = "/run/agenix/autoUpdateNotify";
                    emailFrom = "bot@example.com";
                    emailTo = [ "alice@example.com" ];
                  };
                  neusis.auto-update.enable = true;
                  neusis.auto-update.url = "https://example.com/repo.git";
                  neusis.auto-update.branch = "deploy/canary";
                }
              ];
            };
          in
          pkgs.runCommand "run-auto-update-hook" { } ''
            test -x ${cfg.environment.etc."neusis/auto-update-hook".source}
            touch $out
          '';

        # T2: outlive-comin.sh below a process called as comin is, which goes away while the script
        # still has something to say, as launchd ends comin in the middle of an activation
        run-neusis-outlive-comin =
          pkgs.runCommand "run-neusis-outlive-comin" { script = ./outlive-comin.sh; }
            ''
              export NEUSIS_COMIN_LOG=$PWD/comin.log NEUSIS_PS=${pkgs.unixtools.ps}/bin/ps
              touch comin.log
              {
                echo 'set -e -o pipefail'
                cat $script
                echo 'echo before; touch started; until [ -e gone ]; do sleep 0.1; done'
                echo 'echo after; touch finished'
              } >with
              grep -v 'exec >>' with >without
              for s in with without; do
                rm -f started gone finished
                # its output is read until it has started; then its reader and what ran it are gone
                ${pkgs.runtimeShell} -c "${pkgs.runtimeShell} $s 2>&1 | (until [ -e started ]; do sleep 0.1; done) &
                  until [ -e started ]; do sleep 0.1; done; sleep 0.5" "/bin/comin run --config x"
                touch gone
                sleep 1
                if [ -e finished ]; then echo "$s: finished"; else echo "$s: cut off"; fi
              done | tee result
              grep -q '^with: finished' result
              grep -q '^without: cut off' result
              grep -q '^after' comin.log
              touch $out
            '';
      };
    };
}
