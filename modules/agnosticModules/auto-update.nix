# Pull-based auto-updates with comin (docs/auto-update-spec.md §9).
#
# Registers `flake.agnosticModules.auto-update`, re-exported as
# `nixosModules.auto-update` and `darwinModules.auto-update`. It
# configures comin but does not import it: comin's module is
# platform-specific and an import cannot depend on the platform, so the
# machine imports it, as with agenix:
#
#   imports = [
#     inputs.comin.<nixos|darwin>Modules.comin
#     self.<nixos|darwin>Modules.auto-update
#   ];
#   neusis.services.auto-update = {
#     enable = true;
#     url = "https://github.com/leoank/neusis.git";
#     branch = "deploy/canary";
#     signers = self.neusis.registry.signers.anklab;
#   };
#
# comin polls `branch`, deploys a new head only when it is signed by one
# of `signers`, and switches to `<kind>Configurations.<hostname>`. After
# every deployment the hook appends a JSON line to `logFile` (on darwin
# with the Homebrew delta) and, when `notify.environmentFile` is set,
# alerts through neusis-notify. The anklab policy (branch from the deploy
# group, signers, addresses) is `features.agnostic.auto-update`.
#
# On darwin the hook also points /nix/var/nix/profiles/system at what a
# successful deployment activated: comin switches into a profile of its own,
# and nix-darwin's boot activation applies `profiles/system`, so without this
# a reboot went back to the last manual switch (rogue, 2026-12-08).
#
# With `darwin.signing` comin runs from a copy signed with a fixed identity
# (ADR-0022), so a grant given to it once, App Management for home-manager's
# app copies, survives comin rebuilds (EXP-20261209-0daxns).
#
# A manual switch first runs neusis-switch-check (a NixOS pre-switch
# check, a darwin preActivation step): it refuses a commit that no branch
# comin follows contains yet, since comin would deploy that branch's head
# over it, which on a first enrollment can remove comin. It needs
# `system.configurationRevision` and a GitHub `url`; otherwise it only
# warns.
{ self, inputs, ... }:
{
  flake-file.inputs.comin = {
    url = "github:nlewo/comin/v0.14.0";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.agnosticModules.auto-update =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.services.auto-update;
      system = pkgs.stdenv.hostPlatform.system;

      # Homebrew's owner on darwin hosts that manage it: `brew` refuses to
      # run as root, and comin (and so the hook) runs as root.
      brewUser = if options ? homebrew && config.homebrew.enable then config.system.primaryUser else null;

      # owner/repo when `url` is a GitHub https remote, for the switch check.
      githubRepo =
        let
          m = builtins.match "https://github.com/([^/]+/[^/]+)" cfg.url;
        in
        if m == null then null else lib.removeSuffix ".git" (lib.head m);

      switchCheck = pkgs.writeShellScript "neusis-auto-update-switch-check" ''
        if ! ${lib.getExe self.packages.${system}.neusis-switch-check} ${
          lib.escapeShellArgs [
            (toString config.system.configurationRevision)
            githubRepo
            cfg.branch
            (lib.head config.services.comin.remotes).branches.testing.name
          ]
        }; then
          # The rebuild tools point the system profile at the new generation
          # before activating it; point it back, or the next boot would
          # activate what was just refused.
          profile=/nix/var/nix/profiles/system
          current=$(${pkgs.coreutils}/bin/readlink -f /run/current-system)
          if [ "$(${pkgs.coreutils}/bin/readlink -f "$profile")" != "$current" ]; then
            ${config.nix.package}/bin/nix-env -p "$profile" --set "$current"
          fi
          exit 1
        fi
      '';

      # ADR-0022: comin from a copy signed as `signing.identifier`, made by a launchd job of
      # its own. comin's bin/comin is a wrapper (git's config and PATH) around
      # .comin-wrapped, the process macOS keys a grant on, so that binary is what gets
      # signed, and the launcher is comin's own wrapper with only its last line changed:
      # it runs the copy once the job has signed this build. As the daemon (`run`) it waits
      # for the signing, which at boot and after an update runs beside it; as the CLI it
      # does not wait. It names the build, so a comin update still changes the plist.
      cominPackage = inputs.comin.packages.${system}.comin;
      cominBinary = "${cominPackage}/bin/.comin-wrapped";
      signing = cfg.darwin.signing;
      signedDir = "/Library/Application Support/neusis/signed/${signing.identifier}";
      signedComin =
        pkgs.runCommand "comin-signed-${cominPackage.version}" { meta.mainProgram = "comin"; }
          ''
            wrapper=${cominPackage}/bin/comin
            # the wrapper ends in this exec, or the launcher would not be comin's setup
            case "$(tail -n 1 "$wrapper")" in
              ${lib.escapeShellArg ''exec -a "$0" "${cominBinary}"''}*) ;;
              *) echo "comin's wrapper does not end in its exec of ${cominBinary}" >&2; exit 1 ;;
            esac
            mkdir -p $out/bin
            head -n -1 "$wrapper" > $out/bin/comin
            cat >> $out/bin/comin <<'EOF'
            copy=${lib.escapeShellArg "${signedDir}/comin"}
            program=${cominBinary}
            signed() { [ -x "$copy" ] && [ "$(${pkgs.coreutils}/bin/cat "$copy.source" 2>/dev/null)" = "$program signed" ]; }
            if [ "''${1:-}" = run ]; then
              n=0
              while ! signed && [ "$n" -lt 120 ]; do
                ${pkgs.coreutils}/bin/sleep 1
                n=$((n + 1))
              done
            fi
            if signed; then exec -a "$0" "$copy" "$@"; fi
            exec -a "$0" "$program" "$@"
            EOF
            chmod +x $out/bin/comin
          '';

      allowedSignersFile = pkgs.writeText "neusis-allowed-signers" (
        self.neusis.lib.autoUpdate.allowedSigners cfg.signers
      );

      hook = pkgs.writeShellApplication {
        name = "neusis-auto-update-hook";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gnused
          pkgs.jq
          self.packages.${system}.neusis-notify
        ];
        text = ''
          log=${lib.escapeShellArg cfg.logFile}
          state=/var/lib/neusis-auto-update
          mkdir -p "$(dirname "$log")" "$state"

          status=''${COMIN_STATUS:-unknown}
          host=''${COMIN_HOSTNAME:-unknown}
          sha=''${COMIN_GIT_SHA:-}
          short=''${sha:0:12}

          # Homebrew delta since the previous deployment (darwin only).
          brew=null
          ${lib.optionalString (brewUser != null) ''
            now=$(mktemp)
            {
              /usr/bin/sudo -H -u ${lib.escapeShellArg brewUser} env HOMEBREW_NO_AUTO_UPDATE=1 \
                ${config.homebrew.prefix}/bin/brew list --formula --versions | sed 's/^/formula /'
              /usr/bin/sudo -H -u ${lib.escapeShellArg brewUser} env HOMEBREW_NO_AUTO_UPDATE=1 \
                ${config.homebrew.prefix}/bin/brew list --cask --versions | sed 's/^/cask /'
            } | sort > "$now" || true
            if [ -f "$state/brew.txt" ]; then
              brew=$(jq -n \
                --rawfile old "$state/brew.txt" --rawfile new "$now" \
                '($old | split("\n") | map(select(. != ""))) as $o
                 | ($new | split("\n") | map(select(. != ""))) as $n
                 | { added: ($n - $o), removed: ($o - $n) }')
            fi
            mv -f "$now" "$state/brew.txt"
          ''}

          jq -cn \
            --arg time "$(date -u +%Y-%m-%dT%H:%M:%SZ)" \
            --arg host "$host" \
            --arg status "$status" \
            --arg sha "$sha" \
            --arg ref "''${COMIN_GIT_REF:-}" \
            --arg generation "''${COMIN_GENERATION:-}" \
            --arg error "''${COMIN_ERROR_MSG:-}" \
            --argjson brew "$brew" \
            '{ time: $time, host: $host, status: $status, sha: $sha, ref: $ref,
               generation: $generation, error: $error, brew: $brew }' >> "$log"

          ${lib.optionalString (options ? launchd) ''
            # comin switched into its own profile; make the boot activation apply this too
            if [ "$status" = "done" ]; then
              profile=/nix/var/nix/profiles/system
              current=$(readlink -f /run/current-system)
              if [ "$(readlink -f "$profile")" != "$current" ]; then
                ${config.nix.package}/bin/nix-env -p "$profile" --set "$current" \
                  || echo "neusis-auto-update-hook: could not point $profile at $current" >&2
              fi
            fi
          ''}

          ${lib.optionalString (cfg.notify.environmentFile != null) ''
            export NTFY_URL=${lib.escapeShellArg cfg.notify.ntfyUrl}
            export ALERT_FROM=${lib.escapeShellArg (toString cfg.notify.emailFrom)}
            export ALERT_TO=${lib.escapeShellArg (lib.concatStringsSep "," cfg.notify.emailTo)}
            env=${lib.escapeShellArg cfg.notify.environmentFile}
            subject="''${COMIN_GIT_MSG%%$'\n'*}"
            if [ "$status" = "failed" ]; then
              neusis-notify --env-file "$env" --priority high --tags warning \
                --title "auto-update failed on $host" \
                "$host failed to deploy $short ($subject): ''${COMIN_ERROR_MSG:-no error message}" \
                || echo "neusis-auto-update-hook: notification failed" >&2
            ${lib.optionalString cfg.notify.onSuccess ''
              elif [ "$status" = "done" ]; then
                neusis-notify --env-file "$env" --priority min --tags white_check_mark --no-email \
                  --title "$host deployed $short" "$subject" \
                  || echo "neusis-auto-update-hook: notification failed" >&2
            ''}
            fi
          ''}
        '';
      };
    in
    {
      options.neusis.services.auto-update = {
        enable = lib.mkEnableOption "pull-based auto-updates from a git branch (comin)";

        url = lib.mkOption {
          type = lib.types.str;
          example = "https://github.com/leoank/neusis.git";
          description = "Git remote holding the flake with this host's configuration.";
        };

        branch = lib.mkOption {
          type = lib.types.str;
          example = "deploy/canary";
          description = "Branch comin follows; its head is deployed with `switch`.";
        };

        pollPeriod = lib.mkOption {
          type = lib.types.ints.positive;
          default = 60;
          description = "Seconds between polls of `branch`.";
        };

        buildTimeout = lib.mkOption {
          type = lib.types.ints.positive;
          default = 3600;
          description = ''
            Seconds comin lets a build run before cancelling it. comin's own
            default (1800) is shorter than a cold build of a custom kernel
            (curiosity's NVIDIA kernel on a fresh live-disk store).
          '';
        };

        signers = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                principal = lib.mkOption { type = lib.types.str; };
                key = lib.mkOption { type = lib.types.str; };
              };
            }
          );
          default = [ ];
          description = ''
            Trusted commit signers (`registry.signers.<lab>` entries). A
            head not signed by one of them is not deployed. Empty
            disables the check, which warns.
          '';
        };

        logFile = lib.mkOption {
          type = lib.types.str;
          default = "/var/log/neusis/auto-update.jsonl";
          description = "One JSON line per deployment is appended here.";
        };

        darwin.signing = {
          enable = lib.mkEnableOption ''
            running comin from a copy signed with a fixed identity (Darwin only, ADR-0022),
            so a grant given to it once (App Management, which home-manager's app copies
            need) survives comin rebuilds'';
          keyFile = lib.mkOption {
            type = lib.types.str;
            example = "/run/agenix/neusisCodesignSystem";
            description = "Runtime path to the PEM private key, readable by root only. Never a store path.";
          };
          certFile = lib.mkOption {
            type = lib.types.path;
            description = "The identity's PEM certificate (public).";
          };
          identifier = lib.mkOption {
            type = lib.types.str;
            default = "dev.leoank.comin";
            description = "The code-signing identifier; changing it costs a re-grant.";
          };
        };

        notify = {
          environmentFile = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            example = "/run/agenix/autoUpdateNotify";
            description = ''
              Dotenv file with the neusis-notify credentials
              (`NTFY_TOPIC`, optional `NTFY_TOKEN`, `POSTMARK_API_KEY`),
              typically an agenix secret. `null` disables notifications;
              the deploy log is still written.
            '';
          };
          ntfyUrl = lib.mkOption {
            type = lib.types.str;
            default = "https://ntfy.sh";
            description = "ntfy server.";
          };
          emailFrom = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Sender address (a confirmed Postmark sender signature or domain). `null` sends no email.";
          };
          emailTo = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Recipients of failure emails.";
          };
          onSuccess = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Also announce successful deployments (ntfy only, minimum priority).";
          };
        };
      };

      # Everything comin-related is defined only when comin's module is
      # imported: a definition of an undeclared option fails even under a
      # false mkIf, which would break evaluating this module alone (the
      # docs site does). Enabling it without comin fails an assertion.
      config = lib.mkIf cfg.enable (
        {
          assertions = [
            {
              assertion = options ? services.comin;
              message = "neusis.services.auto-update needs comin's module: import inputs.comin.${
                if options ? launchd then "darwinModules" else "nixosModules"
              }.comin next to it.";
            }
          ];
        }
        // lib.optionalAttrs (options ? services.comin) (
          {
            warnings = lib.optional (cfg.signers == [ ]) ''
              neusis.services.auto-update: no signers, so comin deploys any
              commit on ${cfg.branch}. Set `signers` to require signed heads.
            '';

            services.comin = {
              enable = true;
              # comin's own module prefers `pkgs.comin` (mkDefault); pin the
              # binary to the flake the module comes from so the two agree on
              # the config schema even once nixpkgs carries an older comin.
              package = if options ? launchd && signing.enable then signedComin else cominPackage;
              remotes = [
                {
                  name = "origin";
                  inherit (cfg) url;
                  branches = {
                    main.name = cfg.branch;
                  }
                  # Darwin has no `test`: there is no boot entry to leave alone, and
                  # nix-darwin's activate-system daemon, reloaded during activation,
                  # re-applies the system profile, so a test deployment put the old
                  # /etc and user profile back (rogue, 2026-11-19). The testing branch
                  # deploys with `switch` there.
                  // lib.optionalAttrs (options ? launchd) {
                    testing.operation = "switch";
                  };
                  poller.period = cfg.pollPeriod;
                }
              ];
              inherit (cfg) buildTimeout;
              sshAllowedSignersPath = lib.mkIf (cfg.signers != [ ]) "${allowedSignersFile}";
              postDeploymentCommand = lib.getExe hook;
            };
          }
          // lib.optionalAttrs (options ? system.preSwitchChecks) {
            system.preSwitchChecks.neusis-auto-update = lib.mkIf (githubRepo != null) "${switchCheck}";
          }
          // lib.optionalAttrs (options ? launchd) {
            system.activationScripts.preActivation.text = lib.mkIf (githubRepo != null) (
              lib.mkBefore "${switchCheck}\n"
            );

            # comin runs the activation as its own child. When the plist
            # changes (any comin, config or nixpkgs bump), nix-darwin's
            # activation unloads comin first, and launchd then kills comin's
            # whole process group, the activation with it: the new plist is
            # never loaded and comin stays down (rogue, 2026-11-17). With the
            # group abandoned only comin stops; the activation, writing to
            # comin's log file, goes on to copy and load the new plist,
            # which starts the new comin, as systemd does on NixOS.
            # ADR-0022: signs each comin build into the copy the launcher runs. Its plist names
            # the build, so a comin update reloads (and so reruns) it. Nothing to restart: the
            # same activation loads comin's new plist, whose launcher waits for the copy.
            launchd.daemons.comin-sign = lib.mkIf signing.enable {
              script = self.neusis.lib.darwinSigning.mkSignScript {
                inherit pkgs;
                inherit (signing) identifier keyFile certFile;
                name = "comin";
                program = cominBinary;
                dir = signedDir;
              };
              serviceConfig = {
                Label = "org.neusis.comin-sign";
                RunAtLoad = true;
                StandardErrorPath = "/Library/Logs/comin-sign.log";
              };
            };

            launchd.daemons.comin.serviceConfig = {
              AbandonProcessGroup = true;
              # nix-darwin's activate-user calls grep (comin's module puts
              # only nix, git and openssh on PATH).
              EnvironmentVariables.PATH = lib.mkForce (
                lib.makeBinPath [
                  config.nix.package
                  pkgs.git
                  pkgs.openssh
                  pkgs.gnugrep
                ]
              );
            };
          }
        )
      );
    };
}
