# Pull-based auto-updates with comin (docs/auto-update-spec.md §9).
#
# Registers `flake.systemModules.auto-update`, re-exported as
# `nixosModules.auto-update` and `darwinModules.auto-update`. It imports
# comin's module for the platform itself:
#
# In a lab with `repo.url`, `signers` and deploy groups a machine that names its group only
# enables it. Outside one:
#
#   imports = [ self.<nixos|darwin>Modules.auto-update ];
#   neusis.auto-update = {
#     enable = true;
#     url = "https://github.com/example/fleet.git";
#     branch = "deploy/canary";
#     signers = [ { principal = …; key = …; } ];
#   };
#
# comin polls `branch`, deploys a new head only when it is signed by one
# of `signers`, and switches to `<kind>Configurations.<hostname>`. After
# every deployment the hook appends a JSON line to `logFile` (on darwin
# with the Homebrew delta) and, when `notify.environmentFile` is set,
# alerts through neusis-notify.
#
# On darwin every activation points /nix/var/nix/profiles/system at what it
# activates: comin switches into a profile of its own, and nix-darwin's boot
# activation applies `profiles/system`, so without this a reboot went back to
# the last manual switch (seen on a Mac, 2026-12-08). It is an activation step, not the
# deploy hook, because a deploy that changes comin's own plist restarts comin
# mid-deploy and the hook never runs (2026-12-09). It runs first, as
# darwin-rebuild does before activating, with an EXIT trap pointing the profile
# back if the activation fails: moved last, a switch that adds or removes an
# /etc file reloaded `activate-system` (its script lists /etc) while the profile
# was still the old system, and its boot activation relinked /etc to it
# (seen on a Mac, 2026-12-21; EXP-20261221-dwc865).
#
# With `darwin.signing` comin's daemon starts a copy of comin signed with a
# fixed identity (ADR-0022), so a grant given to it once, App Management for
# home-manager's app copies, survives comin rebuilds (EXP-20261209-0daxns). The
# machine's signing job makes the copy, with the machine's key (`neusis.signing`,
# ADR-0033).
#
# A machine that is switched to follow another repository has comin start afresh
# (comin-moved.sh): it would refuse every commit of the new one, as not being on
# top of what it deployed last. On NixOS that switch also restarts comin, which
# otherwise restarts by itself only after a deployment of its own.
#
# A manual switch first runs `neusis update check` (a NixOS pre-switch
# check, a darwin preActivation step): it refuses a commit that no branch
# comin follows contains yet, since comin would deploy that branch's head
# over it, which on a first enrollment can remove comin. It needs
# `system.configurationRevision`; without it, or when it cannot reach the
# repository, it only warns.
#
# A private repository is read with an ssh key that may read it and nothing
# else (`deployKeyFile`, the lab's `repo.deployKeyFile`), by comin and by the
# switch check alike (EXP-20261224-fmgs09).
{ self, inputs, ... }:
{
  flake-file.inputs.comin = {
    url = "github:nlewo/comin/v0.15.0";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.systemModules.auto-update =
    {
      config,
      _class,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.auto-update;
      host = config.neusis.host;
      lab = config.neusis.lab;
      # the deploy group the machine follows, if its lab puts it in one
      group =
        if host == null || host.deployGroup or null == null then
          null
        else
          lab.deployGroups.${host.deployGroup};
      # an option's default from the lab, where there is one
      fromLab = value: otherwise: if lab == null then otherwise else value lab;
      system = pkgs.stdenv.hostPlatform.system;

      # Homebrew's owner on darwin hosts that manage it: `brew` refuses to
      # run as root, and comin (and so the hook) runs as root.
      brewUser = if options ? homebrew && config.homebrew.enable then config.system.primaryUser else null;

      deployKey = import ./_deploy-key.nix {
        inherit
          lib
          pkgs
          lab
          cfg
          ;
        age = config.age or null;
        prefix = "neusis.auto-update";
      };

      switchCheck = pkgs.writeShellScript "neusis-auto-update-switch-check" ''
        ${deployKey.gitEnvironment}if ! ${lib.getExe self.packages.${system}.neusis-update.check} ${
          lib.escapeShellArgs [
            (toString config.system.configurationRevision)
            cfg.url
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
      # .comin-wrapped, so that binary is what gets signed, and the daemon starts the copy
      # itself, with the wrapper's environment: macOS judges a grant on the program launchd
      # starts, not one it is handed to by exec (deskflow's Accessibility, 2026-12-09).
      cominPackage = inputs.comin.packages.${system}.comin;
      cominBinary = "${cominPackage}/bin/.comin-wrapped";
      signing = cfg.darwin.signing;
      # what comin's wrapper sets (comin's nix/package.nix): git trusts every repository
      # owner and runs no hooks
      cominGitConfig = pkgs.writeText "comin-git.config" ''
        [safe]
           directory = *
        [core]
           hooksPath = /dev/null
      '';
      cominConfigYaml =
        (import "${inputs.comin}/nix/comin-config.nix" { inherit config pkgs lib; }).cominConfigYaml;

      allowedSignersFile = pkgs.writeText "neusis-allowed-signers" (
        self.neusis.lib.autoUpdate.allowedSigners cfg.signers
      );

      cominState = "/var/lib/comin";
      cominMoved = "${lib.getExe (
        pkgs.writeShellApplication {
          name = "neusis-comin-moved";
          runtimeInputs = [
            pkgs.coreutils
            pkgs.git
          ];
          text = builtins.readFile ./comin-moved.sh;
        }
      )}";
      cominMovedArgs = "${cominState} ${lib.escapeShellArg cfg.url}";

      # comin is told this path and not the hook's own in the store: its settings are named in its
      # plist, so with that one every change of the hook, or of a program in it, had launchd restart
      # comin in the middle of the deploy that brought it. comin then took the deploy for failed, and
      # the hook never ran (a Mac, 2026-12-25).
      hookEtc = "neusis/auto-update-hook";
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
      imports = [
        inputs.comin."${_class}Modules".comin
        self.systemModules.signing
        self.systemModules.context
        self.systemModules.cli
      ];

      options.neusis.auto-update = {
        enable = lib.mkEnableOption "pull-based auto-updates from a git branch (comin)";

        url = lib.mkOption {
          type = lib.types.str;
          default = fromLab (l: l.repo.url) null;
          defaultText = lib.literalMD "the lab's `repo.url`";
          example = "https://github.com/example/fleet.git";
          description = "Git remote holding the flake with this host's configuration.";
        };

        inherit (deployKey.options) deployKeyFile knownHosts;

        branch = lib.mkOption {
          type = lib.types.str;
          default =
            if group != null then
              group.branch
            else
              throw "neusis.auto-update.branch: not set, and `${config.networking.hostName}` is in no deploy group of a lab";
          defaultText = lib.literalMD "the branch of the machine's deploy group";
          example = "deploy/canary";
          description = "Branch comin follows; its head is deployed with `switch`.";
        };

        pollPeriod = lib.mkOption {
          type = lib.types.ints.positive;
          default = if group != null then group.pollPeriod else 60;
          defaultText = lib.literalMD "the deploy group's `pollPeriod`, else 60";
          description = "Seconds between polls of `branch`.";
        };

        buildTimeout = lib.mkOption {
          type = lib.types.ints.positive;
          default = 3600;
          description = ''
            Seconds comin lets a build run before cancelling it. comin's own
            default (1800) is shorter than a cold build of a custom kernel
            (an NVIDIA kernel on a fresh live-disk store).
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
            Trusted commit signers. The lab's are always among them. A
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
            need) survives comin rebuilds. The machine's signing job (`neusis.signing`,
            with its key) makes the copy'';
          identifier = lib.mkOption {
            type = lib.types.str;
            default = "org.neusis.comin";
            description = "The code-signing identifier; changing it costs a re-grant.";
          };
        };

        notify = {
          environmentFile = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = fromLab (
              l:
              if l.notify.environmentFile == null then
                null
              else
                (config.age.secrets.autoUpdateNotify or (throw ''
                  neusis.auto-update.notify.environmentFile: the lab's credentials are only on a machine
                  with `neusis.auto-update` on; to alert without it, declare `age.secrets.autoUpdateNotify`'')
                ).path
            ) null;
            defaultText = lib.literalMD "the lab's `notify.environmentFile`, decrypted";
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
            default = fromLab (l: l.notify.ntfyUrl) "https://ntfy.sh";
            defaultText = lib.literalMD "the lab's `notify.ntfyUrl`";
            description = "ntfy server.";
          };
          emailFrom = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = fromLab (l: l.notify.emailFrom) null;
            defaultText = lib.literalMD "the lab's `notify.emailFrom`";
            description = "Sender address (a confirmed Postmark sender signature or domain). `null` sends no email.";
          };
          emailTo = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = fromLab (l: l.notify.emailTo) [ ];
            defaultText = lib.literalMD "the lab's `notify.emailTo`";
            description = "Recipients of failure emails.";
          };
          onSuccess = lib.mkOption {
            type = lib.types.bool;
            default = fromLab (l: l.notify.onSuccess) true;
            defaultText = lib.literalMD "the lab's `notify.onSuccess`";
            description = "Also announce successful deployments (ntfy only, minimum priority).";
          };
        };
      };

      config = lib.mkMerge [
        # the lab's alert credentials
        (lib.optionalAttrs (options ? age) (
          lib.mkIf (cfg.enable && lab != null && lab.notify.environmentFile != null) {
            age.secrets.autoUpdateNotify.rekeyFile = lab.notify.environmentFile;
          }
        ))

        # the key to a private repository
        (lib.optionalAttrs (options ? age) { age.secrets = lib.mkIf cfg.enable deployKey.secrets; })

        (lib.mkIf (cfg.enable && lab != null) { neusis.auto-update.signers = lab.signers; })

        (lib.mkIf cfg.enable {
          neusis.cli.enable = true;
          environment.etc.${hookEtc}.source = lib.getExe hook;
          environment.systemPackages = [
            self.packages.${system}.neusis-update
          ]
          ++ lib.optional (cfg.notify.environmentFile != null) self.packages.${system}.neusis-notify;
        })

        # comin's root daemon lacks macOS's App Management, so home-manager's check for it
        # aborted every unattended deploy (docs/history/porting.md, 2026-11-01).
        (lib.optionalAttrs (_class == "darwin" && options ? home-manager) (
          lib.mkIf cfg.enable {
            home-manager.sharedModules = [
              { targets.darwin.copyApps.enableChecks = lib.mkDefault false; }
            ];
          }
        ))

        (lib.mkIf cfg.enable (
          {
            warnings = lib.optional (cfg.signers == [ ]) ''
              neusis.auto-update: no signers, so comin deploys any
              commit on ${cfg.branch}. Set `signers` to require signed heads.
            '';

            services.comin = {
              enable = true;
              # comin's own module prefers `pkgs.comin` (mkDefault); pin the
              # binary to the flake the module comes from so the two agree on
              # the config schema even once nixpkgs carries an older comin.
              package = cominPackage;
              remotes = [
                (
                  {
                    name = "origin";
                    inherit (cfg) url;
                    branches = {
                      main.name = cfg.branch;
                    }
                    # Darwin has no `test`: there is no boot entry to leave alone, and
                    # nix-darwin's activate-system daemon, reloaded during activation,
                    # re-applies the system profile, so a test deployment put the old
                    # /etc and user profile back (2026-11-19). The testing branch
                    # deploys with `switch` there.
                    // lib.optionalAttrs (_class == "darwin") {
                      testing.operation = "switch";
                    };
                    poller.period = cfg.pollPeriod;
                  }
                  // lib.optionalAttrs (cfg.deployKeyFile != null) {
                    auth = {
                      # comin logs in as this and not as the user the url names
                      username =
                        let
                          named = builtins.match "(ssh://)?([^@/:]+)@.*" cfg.url;
                        in
                        if named == null then "git" else lib.elemAt named 1;
                      ssh_deploy_key_path = cfg.deployKeyFile;
                      ssh_known_hosts_path = "${deployKey.knownHostsFile}";
                    };
                  }
                )
              ];
              inherit (cfg) buildTimeout;
              sshAllowedSignersPath = lib.mkIf (cfg.signers != [ ]) "${allowedSignersFile}";
              postDeploymentCommand = "/etc/${hookEtc}";
              # One try per commit: comin's default retries a failed build for ever.
              buildAttemptsLimit = 1;
              # comin's default group, `users`, is not on Darwin, where its socket, and so
              # `comin status` and `suspend`, then silently never come up.
              grpc = lib.optionalAttrs (_class == "darwin") { unix_socket_group = "admin"; };
            };
          }
          // lib.optionalAttrs (_class == "nixos") {
            system.preSwitchChecks.neusis-auto-update = "${switchCheck}";

            systemd.services.comin.serviceConfig.ExecStartPre = [ "${cominMoved} forget ${cominMovedArgs}" ];
            # The unit changes with the url alone, so only a switch to another repository runs it.
            systemd.services.neusis-comin-moved = {
              description = "Restart comin for the repository it follows now";
              wantedBy = [ "multi-user.target" ];
              after = [ "comin.service" ];
              path = [ config.systemd.package ];
              serviceConfig = {
                Type = "oneshot";
                RemainAfterExit = true;
              };
              script = ''
                ${cominMoved} moved ${cominMovedArgs} || exit 0
                # A deployment of comin's own runs inside it, and it restarts itself afterwards.
                for p in $(cat /sys/fs/cgroup/system.slice/comin.service/cgroup.procs 2>/dev/null); do
                  if tr '\0' ' ' <"/proc/$p/cmdline" 2>/dev/null | grep -q switch-to-configuration; then
                    exit 0
                  fi
                done
                systemctl restart --no-block comin.service
              '';
            };
          }
          // lib.optionalAttrs (_class == "darwin") {
            system.activationScripts.preActivation.text = lib.mkMerge [
              (lib.mkBefore "${switchCheck}\n")
              (lib.mkBefore ''
                NEUSIS_COMIN_LOG=${config.launchd.daemons.comin.serviceConfig.StandardOutPath}
                ${builtins.readFile ./outlive-comin.sh}
              '')
              # before launchd starts the new comin, which rewrites what this reads
              ''
                if [ -z "''${DRY_RUN:-}" ] && ${cominMoved} moved ${cominMovedArgs}; then
                  touch ${cominState}/moved
                fi
              ''
              # The boot profile follows what is activated (see the header): before the
              # launchd step can reload activate-system, after the switch check. An activation
              # that fails points it back, so only one that got through everything keeps it;
              # one that is killed keeps the new system, as darwin-rebuild does. A manual
              # darwin-rebuild has set the profile already, and this does nothing.
              ''
                if [ -z "''${DRY_RUN:-}" ]; then
                  neusisBootWas=$(readlink -f /nix/var/nix/profiles/system)
                  neusisActivating=$(readlink -f "$systemConfig")
                  if [ "$neusisBootWas" != "$neusisActivating" ]; then
                    echo "pointing the system profile at $neusisActivating, so a reboot keeps it" >&2
                    ${config.nix.package}/bin/nix-env -p /nix/var/nix/profiles/system --set "$neusisActivating"
                    neusisBootBack() {
                      neusisRc=$?
                      if [ "$neusisRc" -ne 0 ]; then
                        echo "activation failed ($neusisRc): pointing the system profile back at $neusisBootWas" >&2
                        ${config.nix.package}/bin/nix-env -p /nix/var/nix/profiles/system --set "$neusisBootWas"
                      fi
                    }
                    trap neusisBootBack EXIT
                  fi
                fi
              ''
            ];

            # launchd starts comin itself (a grant is judged on what it starts), so its state cannot
            # be seen to before each start: it is stopped once for it, with the new one loaded.
            system.activationScripts.postActivation.text = ''
              if [ -e ${cominState}/moved ]; then
                /bin/launchctl bootout system/com.github.nlewo.comin 2>/dev/null || true
                rm -rf ${cominState}/repository
                [ ! -e ${cominState}/store.json ] ||
                  mv -f ${cominState}/store.json ${cominState}/store.json.before-move
                rm -f ${cominState}/moved
                echo "comin follows ${cfg.url} now, and starts afresh" >&2
                for _ in 1 2 3 4 5; do
                  /bin/launchctl bootstrap system /Library/LaunchDaemons/com.github.nlewo.comin.plist && break
                  sleep 1
                done
              fi
            '';

            # comin runs the activation as its own child. When the plist
            # changes (any comin, config or nixpkgs bump), nix-darwin's
            # activation unloads comin first, and launchd then kills comin's
            # whole process group, the activation with it: the new plist is
            # never loaded and comin stays down (2026-11-17). With the
            # group abandoned only comin stops; the activation, writing to
            # comin's log file, goes on to copy and load the new plist,
            # which starts the new comin, as systemd does on NixOS.
            # ADR-0022: the machine's signing job signs each comin build into the copy the
            # daemon runs, then reloads comin onto it. A comin update changes that job, so it
            # reruns; that activation has already restarted comin on the old copy (the
            # daemon's environment names the build too), so it is reloaded once more.
            neusis.signing.programs.comin = lib.mkIf signing.enable {
              inherit (signing) identifier;
              program = cominBinary;
              restart = [ "com.github.nlewo.comin" ];
            };
            launchd.daemons.comin.command = lib.mkIf signing.enable (lib.mkForce "");

            launchd.daemons.comin.serviceConfig = {
              AbandonProcessGroup = true;
              ProgramArguments = lib.mkIf signing.enable (
                [ config.neusis.signing.programs.comin.path ]
                ++ lib.optional config.services.comin.debug "--debug"
                ++ [
                  "run"
                  "--config"
                  "${cominConfigYaml}"
                ]
              );
              EnvironmentVariables = {
                # nix-darwin's activate-user calls grep (comin's module puts
                # only nix, git and openssh on PATH).
                PATH = lib.mkForce (
                  lib.makeBinPath [
                    config.nix.package
                    pkgs.git
                    pkgs.openssh
                    pkgs.gnugrep
                  ]
                );
                GIT_CONFIG_SYSTEM = lib.mkIf signing.enable "${cominGitConfig}";
                # the build the copy should be, so a comin update changes the plist
                NEUSIS_COMIN_BUILD = lib.mkIf signing.enable cominBinary;
              };
            };
          }
        ))
      ];
    };
}
