# home-update: a standalone home-manager home that updates itself like comin (ADR-0031), for a
# Linux machine whose system is not ours but has a systemd user manager (the lab's servers,
# users/ank/hosts/cslab.nix). A user timer runs neusis-follow (homeModules/_home-follow), the
# step the spark homes' cron tick also uses: it picks `branch`'s new head, or `testingBranch`'s
# when that is on top of it, once an allowed signer signed it; the service then builds this
# home's `homeConfigurations.<configName>` at that commit and activates it. A head is tried once,
# a failed one again after an hour. With lingering, the timer runs without a login.
{ ... }:
{
  flake.homeModules.home-update =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.home-update;
      follow = lib.getExe (pkgs.callPackage ./_home-follow { });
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
      options.neusis.home-update = {
        enable = lib.mkEnableOption "updating this standalone home from a deploy branch, like comin (ADR-0031)";
        configName = lib.mkOption {
          type = lib.types.str;
          example = "ank@oppy";
          description = "The flake's `homeConfigurations` entry to build and activate.";
        };
        flake = lib.mkOption {
          type = lib.types.str;
          default = "github:leoank/neusis";
          description = "The flake to build from, given a revision as `<flake>/<rev>` (as `github:` takes one).";
        };
        url = lib.mkOption {
          type = lib.types.str;
          default = "https://github.com/leoank/neusis.git";
          description = "The git remote `flake` comes from, for the branches' heads and their signatures.";
        };
        branch = lib.mkOption {
          type = lib.types.str;
          example = "deploy/canary";
          description = "The deploy branch to follow.";
        };
        testingBranch = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "testing-oppy";
          description = ''
            Also follow this branch, as comin follows its testing branch: when its head is on top
            of `branch`'s, switch to it instead. Signed the same way.
          '';
        };
        signers = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                principal = lib.mkOption {
                  type = lib.types.str;
                  description = "The committer email the key signs as.";
                };
                key = lib.mkOption {
                  type = lib.types.str;
                  description = "`<type> <base64>` of the ssh public key.";
                };
              };
            }
          );
          description = "Who may sign a head the home switches to (`git verify-commit`, ssh keys).";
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
      };

      config = lib.mkIf cfg.enable {
        neusis.home-update.script = update;
        assertions = [
          {
            assertion = cfg.signers != [ ];
            message = "neusis.home-update: needs at least one signer.";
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
