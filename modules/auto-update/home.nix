# home-update: a standalone home-manager home that updates itself like comin (ADR-0031), for a
# Linux machine whose system is not ours but has a systemd user manager (a lab's
# servers, say). A user timer runs `neusis update follow` (update/), the step a proot home's cron tick also
# uses: it picks `branch`'s new head, or `testingBranch`'s
# when that is on top of it, once an allowed signer signed it; the service then builds this
# home's `homeConfigurations.<configName>` at that commit and activates it. A head is tried once,
# a failed one again after an hour. With lingering, the timer runs without a login.
{ self, ... }:
{
  flake.homeModules.auto-update =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.auto-update;
      neusisUpdate = self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-update;
      follow = lib.getExe neusisUpdate.follow;
      allowedSigners = pkgs.writeText "neusis-allowed-signers" (
        lib.concatMapStrings (x: "${x.principal} ${x.key}\n") cfg.signers
      );
      update = pkgs.writeShellScript "neusis-home-update" ''
        set -u
        state=${lib.escapeShellArg cfg.stateDir}
        rev=$(${follow} pick "$state" ${
          lib.escapeShellArgs [
            cfg.url
            cfg.branch
            (if cfg.testingBranch == null then "" else cfg.testingBranch)
            "${allowedSigners}"
          ]
        }) || exit 0
        [ -n "$rev" ] || exit 0
        if g=$(nix build --no-link --print-out-paths \
          ${lib.escapeShellArg cfg.flake}"/$rev#homeConfigurations.\"${cfg.configName}\".activationPackage") &&
          "$g/activate"; then
          ${follow} done "$state" "$rev" ok
        else
          ${follow} done "$state" "$rev" failed
        fi
      '';
    in
    {
      imports = [
        self.homeModules.context
        self.homeModules.cli
      ];

      options.neusis.auto-update = {
        enable = lib.mkEnableOption "updating this standalone home from a deploy branch, like comin (ADR-0031)";
        configName = lib.mkOption {
          type = lib.types.str;
          default =
            if config.neusis.host != null then
              "${config.home.username}@${config.neusis.host.name}"
            else
              throw "neusis.auto-update.configName: not set, and this home is on no machine of a lab";
          defaultText = lib.literalMD "`<user>@<machine>`";
          example = "alice@box1";
          description = "The flake's `homeConfigurations` entry to build and activate.";
        };
        branch = lib.mkOption {
          type = lib.types.str;
          example = "deploy/canary";
          description = "The deploy branch to follow.";
        };
        testingBranch = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "testing-box1";
          description = ''
            Also follow this branch, as comin follows its testing branch: when its head is on top
            of `branch`'s, switch to it instead. Signed the same way.
          '';
        };
        interval = lib.mkOption {
          type = lib.types.str;
          default = "1min";
          description = "How long after the last check the timer checks again (systemd time span).";
        };
        script = lib.mkOption {
          type = lib.types.package;
          readOnly = true;
          description = "The update script the service runs.";
        };
        stateDir = lib.mkOption {
          type = lib.types.str;
          default = "${config.xdg.stateHome}/neusis/home-update";
          defaultText = lib.literalExpression ''"''${config.xdg.stateHome}/neusis/home-update"'';
          description = "`update.seen`, the last head handled, and the commits it fetched.";
        };
      }
      // import ./_home-options.nix {
        inherit lib;
        inherit (config.neusis) lab;
        inherit cfg;
        prefix = "neusis.auto-update";
      };

      config = lib.mkIf cfg.enable {
        neusis.auto-update.script = update;
        neusis.cli.enable = true;
        home.packages = [ neusisUpdate ];
        assertions = [
          {
            assertion = cfg.signers != [ ];
            message = "neusis.auto-update: needs at least one signer.";
          }
        ];

        systemd.user.services.neusis-home-update = {
          Unit = {
            Description = "Follow ${cfg.branch} and switch this home to its signed head (ADR-0031)";
            # its own activation reloads the user units; restarting this one would kill it
            X-RestartIfChanged = false;
          };
          Service = {
            Type = "oneshot";
            ExecStart = "${cfg.script}";
            # nix and the system's tools, as a login shell has them
            Environment = [
              "PATH=${config.home.homeDirectory}/.nix-profile/bin:/etc/profiles/per-user/${config.home.username}/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:/usr/bin:/bin"
            ];
          };
        };
        systemd.user.timers.neusis-home-update = {
          Unit.Description = "Check ${cfg.branch} for this home";
          Timer = {
            OnStartupSec = "1min";
            OnUnitInactiveSec = cfg.interval;
          };
          Install.WantedBy = [ "timers.target" ];
        };
      };
    };
}
