# A home-manager home behind a swapped $HOME in proot (ADR-0028), for machines without root
# whose home directory is shared with other machines.
#
# Each machine keeps its home in <root>/hosts/<host>/home on the shared home; a launcher at
# <root>/hosts/<host>/bin/launcher enters proot with the machine's own store bound to /nix and
# that directory bound over $HOME, binding the real home's non-dot entries, `bindBack` and
# <root> back in. home-manager runs unchanged inside, so every file it or any program writes in
# ~ stays on the machine; the other machines see the shared home untouched
# (EXP-20261204-fb3e1p, EXP-20261207-h8n9nd).
#
# The launcher and the ~/.bashrc stub run outside proot, where the store is not visible, so
# activation writes them as plain files into <root> (bound back, so on the shared home).
# Bootstrap on a new machine: build `config.neusis.proot-home.launcher`,
# copy it to <root>/hosts/<host>/bin/launcher and run `launcher switch`.
{ self, ... }:
{
  flake.homeModules.proot-home =
    {
      config,
      options,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.proot-home;
      updates = import ../auto-update/_home-options.nix {
        inherit lib;
        inherit (config.neusis) lab host;
        cfg = cfg.autoUpdate;
        prefix = "neusis.proot-home.autoUpdate";
      };
      deployKey = import ../auto-update/_deploy-key.nix {
        inherit lib pkgs;
        inherit (config.neusis) lab;
        cfg = cfg.autoUpdate;
        age = config.age or null;
        prefix = "neusis.proot-home.autoUpdate";
      };
      home = config.home.homeDirectory;
      q = lib.escapeShellArg;
      bindBack = map (p: "${home}/${p}") cfg.bindBack;
      dinit = import ./_files/dinit.nix {
        inherit lib pkgs home;
        units = config.systemd.user.services;
        names = cfg.services;
        user = config.home.username;
        logDir = "${cfg.stateDir}/log";
      };
      hasServices = cfg.services != [ ];
      # agenix, when the home uses it: where its secrets are, and its mount script, whose path
      # changes with any secret (the launcher restarts the services then)
      secretsDir = config.age.secretsDir or "";
      secretsMount = toString (lib.toList (config.systemd.user.services.agenix.Service.ExecStart or [ ]));
      update = cfg.autoUpdate.branch != null;
      allowedSigners = pkgs.writeText "neusis-allowed-signers" (
        lib.concatMapStrings (x: "${x.principal} ${x.key}\n") cfg.autoUpdate.signers
      );
      fill =
        text:
        lib.replaceStrings
          [
            "@host@"
            "@root@"
            "@storeDir@"
            "@proot@"
            "@nix@"
            "@nixCommandsDir@"
            "@stateDir@"
            "@dinitServices@"
            "@dinit@"
            "@bindBack@"
            "@bindBackText@"
            "@nixConfig@"
            "@trustedPublicKeyFiles@"
            "@flake@"
            "@flakeText@"
            "@configName@"
            "@secretsDir@"
            "@secretsNeedSession@"
            "@secretsMount@"
            "@tickSchedule@"
            "@updateBranch@"
            "@updateUrl@"
            "@updateTesting@"
            "@allowedSigners@"
            "@follow@"
            "@busy@"
            "@gitEnvironment@"
          ]
          [
            cfg.host
            cfg.root
            cfg.storeDir
            cfg.proot
            cfg.nix
            cfg.nixCommandsDir
            cfg.stateDir
            (if hasServices then "${dinit.dir}" else "")
            (if hasServices then "${pkgs.dinit}" else "")
            (lib.concatMapStringsSep " " q bindBack)
            (lib.concatMapStringsSep ", " (p: "~/${p}") cfg.bindBack)
            cfg.nixConfig
            (lib.concatMapStringsSep " " q cfg.trustedPublicKeyFiles)
            cfg.flake
            (if cfg.flake != "" then cfg.flake else "the head of ${toString cfg.autoUpdate.branch}")
            cfg.configName
            secretsDir
            (if lib.hasInfix "XDG_RUNTIME_DIR" secretsDir then "1" else "")
            secretsMount
            (if cfg.tick.schedule != null then cfg.tick.schedule else "")
            (if update then cfg.autoUpdate.branch else "")
            cfg.autoUpdate.url
            (if update && cfg.autoUpdate.testingBranch != null then cfg.autoUpdate.testingBranch else "")
            (if update then "${allowedSigners}" else "")
            (
              if update then
                lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-update.follow
              else
                ""
            )
            (toString cfg.busy)
            (if update then lib.removeSuffix "\n" deployKey.gitEnvironment else "")
          ]
          text;
      dir = "${cfg.root}/hosts/${cfg.host}";
    in
    {
      imports = [ self.homeModules.context ];

      options.neusis.proot-home = {
        enable = lib.mkEnableOption "this home behind a swapped $HOME in proot (ADR-0028)";
        host = lib.mkOption {
          type = lib.types.str;
          example = "box1";
          description = "The machine's short host name (`hostname -s`), which names its directory.";
        };
        configName = lib.mkOption {
          type = lib.types.str;
          example = "alice@box1";
          description = "The flake's `homeConfigurations` entry `launcher switch` builds.";
        };
        flake = lib.mkOption {
          type = lib.types.str;
          default =
            let
              github = builtins.match "https://github.com/(.+)" (lib.removeSuffix ".git" cfg.autoUpdate.url);
            in
            if github == null then "" else "github:${lib.head github}";
          defaultText = lib.literalMD "`autoUpdate.url` as a `github:` reference, or empty";
          description = ''
            The flake `launcher switch` builds from when given none. Empty, for a repository nix
            cannot read by itself: the head of `autoUpdate.branch`, fetched as an update is.
          '';
        };
        root = lib.mkOption {
          type = lib.types.str;
          default = "${home}/.neusis";
          defaultText = lib.literalExpression ''"''${config.home.homeDirectory}/.neusis"'';
          description = ''
            The directory on the real home holding the stub (`bashrc`) and each machine's
            `hosts/<host>/{home,bin/launcher,disable}`. Bound back into every swap.
          '';
        };
        storeDir = lib.mkOption {
          type = lib.types.str;
          example = "/ssd/alice/proot-exp/store-termux";
          description = "The machine's own store root on a local disk, bound to /nix.";
        };
        proot = lib.mkOption {
          type = lib.types.str;
          example = "/ssd/alice/proot-exp/bin/termux/bin/proot";
          description = "proot outside the store (it runs before /nix is bound).";
        };
        nix = lib.mkOption {
          type = lib.types.str;
          example = "/ssd/alice/proot-exp/bin/nix";
          description = "A static nix outside the store.";
        };
        stateDir = lib.mkOption {
          type = lib.types.str;
          example = "/ssd/alice/.neusis";
          description = ''
            The machine's own state on a local disk: the services' supervisor (its socket, pid
            and `log/`) and, by default, `nixCommandsDir`.
          '';
        };
        direnvLayoutDir = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = "${cfg.stateDir}/direnv";
          defaultText = lib.literalExpression ''"''${config.neusis.proot-home.stateDir}/direnv"'';
          description = ''
            Where direnv keeps each project's layout (nix-direnv's cached shell and its GC
            roots), one directory per project, instead of `.direnv/` inside it. Projects on the
            shared home are seen by every machine, and nix-direnv reuses a cached shell without
            checking that its store paths exist, so one machine's `.direnv/` would hand another
            paths its store lacks. On a local disk, per machine. Null keeps direnv's default.
          '';
        };
        nixCommandsDir = lib.mkOption {
          type = lib.types.str;
          default = "${cfg.stateDir}/nixcmds";
          defaultText = lib.literalExpression ''"''${config.neusis.proot-home.stateDir}/nixcmds"'';
          description = ''
            Where the launcher keeps a hard link to `nix` and the legacy commands as symlinks
            to it: on the same filesystem as `nix`.
          '';
        };
        services = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "saarthi-node" ];
          description = ''
            `systemd.user.services` to run, as dinit services inside the swap (there is no
            systemd in proot; EXP-20261207-k9yf4e). The launcher starts dinit detached at login
            when it is not running, and again after a switch that changed them;
            `neusis-services` (dinitctl) controls it. A unit that does not translate
            faithfully fails the evaluation (`_proot-home/dinit.nix` lists what does). Units
            not listed are not run.
          '';
        };
        busy = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default =
            let
              runner = config.neusis.runner or { enable = false; };
            in
            if runner.enable && lib.any (s: lib.elem s cfg.services) runner.services then
              "${lib.getExe self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-runner} busy"
            else
              null;
          defaultText = lib.literalMD "`neusis runner busy`, where the services have a CI runner among them";
          description = ''
            A command that succeeds while the services must not be stopped. A switch that changed them
            restarts them once it no longer does.
          '';
        };
        bindBack = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ".ssh" ];
          example = [
            ".ssh"
            ".config/nix"
          ];
          description = ''
            Dot entries of the real home (relative to it) bound back into the swap, besides
            every non-dot entry. Everything else in the real home's dot entries is hidden.
          '';
        };
        nixConfig = lib.mkOption {
          type = lib.types.lines;
          default = "";
          example = "substituters = https://cache.nixos.org";
          description = "More nix.conf lines for nix inside the swap (NIX_CONFIG).";
        };
        trustedPublicKeyFiles = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = ''
            Files outside the store holding public keys to trust (`extra-trusted-public-keys`),
            read by the launcher at each start; a missing file is skipped.
          '';
        };
        cache = {
          url = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            example = "file:///net/shared/alice/nix-cache";
            description = ''
              A binary cache the machines share (a `file://` one on shared storage). Set, the
              home gets `neusis-cache-push`, and `launcher switch` pushes each new generation's
              closure there, so the next machine on the same commit fetches what this one
              built (EXP-20261209-ep4v62). The machines list it among their substituters
              themselves (`nixConfig`).
            '';
          };
          secretKeyFile = lib.mkOption {
            type = lib.types.str;
            example = "/home/alice/.config/nix/cache-1.sec";
            description = "The cache's signing key, outside the store, readable inside the home.";
          };
        };
        tick.schedule = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "* * * * *";
          description = ''
            When the machine's crontab runs `launcher tick`, which starts the services if they
            are down (after a reboot, with no login) and does `autoUpdate`. The launcher adds
            the line, marked `# neusis-tick`, at its next login, switch or `launcher services`,
            and removes it when this is null. Cron runs outside any login session, so the
            secrets must not live under `$XDG_RUNTIME_DIR`: set `age.secretsDir` to a directory
            of the machine's (EXP-20261209-jygrnc).
          '';
        };
        autoUpdate = {
          branch = lib.mkOption {
            inherit (updates.branch)
              type
              default
              defaultText
              example
              ;
            description = ''
              Follow this branch of `url` like comin: each tick, when its head moved and a
              `signers` key signed it, `launcher switch` to that commit, as fetched. A head is
              tried once, a failed switch again after an hour; a manual switch stays until the
              branch moves. Needs `tick.schedule`; `null` follows nothing.
            '';
          };
          testingBranch = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            example = "testing-box1";
            description = ''
              Also follow this branch, as comin follows its testing branch: when its head is on
              top of `branch`'s, switch to it instead (ADR-0031). Signed the same way.
            '';
          };
          inherit (updates) url signers;
          inherit (deployKey.options) deployKeyFile knownHosts;
        };
        buildServer.enable = lib.mkEnableOption ''
          this machine as a nix builder for the fleet: activation writes
          `<stateDir>/bin/nix-daemon-build`, which runs `launcher daemon`, nix's daemon on stdio
          over the machine's store in the swap. The account's `~/.ssh/authorized_keys` forces
          the fleet build key to that path (`restrict,command="…"`), which is the same on every
          machine sharing the home, so a machine without it runs nothing for the key
          (EXP-20261209-ge7s2z, EXP-20261211-htkkp0)'';
        launcherText = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          description = "The launcher script.";
        };
        stubText = lib.mkOption {
          type = lib.types.str;
          readOnly = true;
          description = "The ~/.bashrc stub.";
        };
        launcher = lib.mkOption {
          type = lib.types.package;
          readOnly = true;
          description = "The launcher as a store file, for the first install on a machine.";
        };
        dinitServices = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          readOnly = true;
          description = "The dinit service files the launcher's dinit reads, by name.";
        };
      };

      config = lib.mkMerge [
        # the key to a private repository
        (lib.optionalAttrs (options ? age) {
          age.secrets = lib.mkIf (cfg.enable && update) deployKey.secrets;
        })
        (lib.mkIf cfg.enable {
          neusis.proot-home = {
            launcherText = fill (builtins.readFile ./_files/launcher.sh);
            stubText = fill (builtins.readFile ./_files/bashrc.sh);
            launcher = pkgs.writeScript "neusis-launcher-${cfg.host}" cfg.launcherText;
            dinitServices = if hasServices then dinit.texts else { };
          };

          # direnv's layouts per machine (`direnvLayoutDir`): <project dir's name>-<sha1 of its path>
          programs.direnv.stdlib = lib.mkIf (cfg.direnvLayoutDir != null) ''
            # neusis proot-home: this machine's own layouts, never .direnv/ in a shared project
            direnv_layout_dir() {
              echo ${q cfg.direnvLayoutDir}/"''${PWD##*/}-$(printf %s "$PWD" | ${pkgs.coreutils}/bin/sha1sum | ${pkgs.coreutils}/bin/cut -c1-40)"
            }
          '';

          home.packages = [
            # the launcher, as `launcher switch` from inside the home (it lives outside the store)
            (pkgs.writeShellScriptBin "launcher" ''
              exec ${q "${dir}/bin/launcher"} "$@"
            '')
          ]
          ++ lib.optional (cfg.cache.url != null) (
            pkgs.writeShellScriptBin "neusis-cache-push" ''
              # neusis-cache-push <store path | ./result link | flake installable>…: push each one's
              # whole closure to ${cfg.cache.url}, signed, and mark the given paths as just
              # pushed; the cache's prune keeps everything a recent path depends on
              # (neusis, modules/proot-home, EXP-20261209-ep4v62). The first push from a machine
              # takes minutes: nix asks the cache about every path once, then remembers.
              set -euo pipefail
              if [ $# -eq 0 ] || [ "$1" = -h ] || [ "$1" = --help ]; then
                echo "usage: neusis-cache-push <store path | ./result link | flake installable>..." >&2
                echo "  e.g. neusis-cache-push .#default    neusis-cache-push ./result" >&2
                exit 2
              fi
              paths=()
              for a in "$@"; do
                if [ -e "$a" ] && p=$(readlink -f "$a") && [ "''${p#/nix/store/}" != "$p" ]; then
                  paths+=("$p")
                else
                  while IFS= read -r p; do paths+=("$p"); done < <(nix build --no-link --print-out-paths "$a")
                fi
              done
              echo "neusis: pushing ''${#paths[@]} closure(s) to ${cfg.cache.url}" >&2
              nix copy --to ${q "${cfg.cache.url}?compression=zstd&secret-key=${cfg.cache.secretKeyFile}"} "''${paths[@]}"
              ${lib.optionalString (lib.hasPrefix "file://" cfg.cache.url) ''
                for p in "''${paths[@]}"; do
                  h=''${p#/nix/store/}
                  touch ${q (lib.removePrefix "file://" cfg.cache.url)}/"''${h%%-*}.narinfo"
                done
              ''}
              echo "neusis: pushed" >&2
            ''
          )
          ++ lib.optional hasServices (
            pkgs.writeShellScriptBin "neusis-services" ''
              # this home's services under dinit (neusis, modules/proot-home), e.g. `neusis-services list`
              exec ${pkgs.dinit}/bin/dinitctl -u -p ${q "${cfg.stateDir}/dinit.sock"} "$@"
            ''
          );

          assertions = [
            {
              assertion = !update || (cfg.tick.schedule != null && cfg.autoUpdate.signers != [ ]);
              message = "neusis.proot-home.autoUpdate: needs tick.schedule and at least one signer.";
            }
            {
              assertion = lib.all (p: p != "" && !(lib.hasPrefix "/" p) && !(lib.hasInfix ".." p)) cfg.bindBack;
              message = "neusis.proot-home.bindBack: paths are relative to the home directory.";
            }
          ]
          ++ lib.mapAttrsToList (name: problems: {
            assertion = false;
            message = "neusis.proot-home.services: ${name}: ${lib.concatStringsSep "; " problems}.";
          }) dinit.problems;

          # Activation inside proot still reaches the machine's real user systemd over the session
          # bus (EXP-20261204-fb3e1p): never reload or start units there. The launcher mounts
          # agenix itself.
          home.activation.reloadSystemd = lib.mkForce (lib.hm.dag.entryAfter [ "linkGeneration" ] "");

          # Outside the launcher, $HOME is the real shared home: activating there would link this
          # machine's files into it for every machine to see. (activate's preamble, which runs
          # before any entry, may still make ~/.nix-defexpr and the profile directory there.)
          home.activation.neusisProotHomeGuard =
            lib.hm.dag.entryBefore
              [
                "checkFilesChanged"
                "checkLinkTargets"
                "writeBoundary"
              ]
              ''
                if [ "''${NEUSIS_PROOT_HOME-}" != ${q dir} ]; then
                  errorEcho "neusis: activate this home through ${dir}/bin/launcher switch, not directly"
                  exit 1
                fi
              '';

          # The launcher and the stub as plain files on the real home (bound back into the swap).
          home.activation.neusisProotHomeLauncher = lib.hm.dag.entryAfter [ "linkGeneration" ] (
            ''
              run install -D -m 0755 ${cfg.launcher} ${q "${dir}/bin/launcher"}
              run install -D -m 0644 ${pkgs.writeText "bashrc" cfg.stubText} ${q "${cfg.root}/bashrc"}
            ''
            + lib.optionalString cfg.buildServer.enable ''
              run install -D -m 0755 ${pkgs.writeText "nix-daemon-build" ''
                #!/bin/sh
                # neusis: the fleet build key's forced command on ${cfg.host} (neusis, modules/proot-home)
                exec ${q "${dir}/bin/launcher"} daemon
              ''} ${q "${cfg.stateDir}/bin/nix-daemon-build"}
            ''
          );
        })
      ];
    };
}
