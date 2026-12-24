# Disk-usage alerts: a timer checks how full each listed mount is and, past its
# threshold, sends one alert through neusis-notify (ntfy and email, the same
# credentials auto-update uses). It alerts again after a day if the mount stays
# full, and forgets once it drops below the threshold.
#
# With `homes.limitGB` it also names, once a week, the homes that are larger than that. Nothing
# stops a home from growing (a quota on its file system would); this tells the administrators.
#
# NixOS only (systemd): there is no `darwinModules.disk-alert`.
{ self, ... }:
{
  flake.nixosModules.disk-alert =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.disk-alert;

      check = pkgs.writeShellApplication {
        name = "neusis-disk-alert";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.gawk
          pkgs.findutils
          self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-notify
        ];
        text = ''
          state=''${STATE_DIRECTORY:-/var/lib/neusis-disk-alert}
          mkdir -p "$state"
          # DISK_ALERT_MOUNTS: "<mount>=<max percent> …"
          for spec in $DISK_ALERT_MOUNTS; do
            mount=''${spec%=*}
            max=''${spec##*=}
            used=$(df -P "$mount" | awk 'NR == 2 { sub("%", "", $5); print $5 }') || continue
            stamp="$state/$(printf %s "$mount" | tr / _)"
            if [ "$used" -lt "$max" ]; then
              rm -f "$stamp"
              continue
            fi
            # once a day while it stays full
            if [ -e "$stamp" ] && [ -z "$(find "$stamp" -mmin +1440)" ]; then
              continue
            fi
            message="$mount is $used% full (alert at $max%)"
            echo "$message" >&2
            if [ -n "''${DISK_ALERT_ENV:-}" ]; then
              neusis-notify --env-file "$DISK_ALERT_ENV" --title "$DISK_ALERT_HOST: disk" \
                --priority high --tags warning "$message" && touch "$stamp"
            else
              touch "$stamp"
            fi
          done
        '';
      };

      homes = pkgs.writeShellApplication {
        name = "neusis-home-alert";
        runtimeInputs = [
          pkgs.coreutils
          self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-notify
        ];
        text = ''
          large=
          # caches are left out: whoever is over the limit can delete them, and should first
          for home in "$HOMES"/*/; do
            size=$(du -sx --block-size=1G --exclude=.cache --exclude=.conda/pkgs "$home" 2>/dev/null | cut -f1) || true
            [ "''${size:-0}" -le "$HOME_LIMIT_GB" ] || large+="$(basename "$home") $size GB"$'\n'
          done
          [ -n "$large" ] || exit 0
          message="homes over $HOME_LIMIT_GB GB:"$'\n'"$large"
          echo "$message" >&2
          [ -z "''${DISK_ALERT_ENV:-}" ] ||
            neusis-notify --env-file "$DISK_ALERT_ENV" --title "$DISK_ALERT_HOST: homes" "$message"
        '';
      };

      environment = {
        DISK_ALERT_HOST = config.networking.hostName;
        NTFY_URL = cfg.notify.ntfyUrl;
        ALERT_FROM = toString cfg.notify.emailFrom;
        ALERT_TO = lib.concatStringsSep "," cfg.notify.emailTo;
      }
      // lib.optionalAttrs (cfg.notify.environmentFile != null) {
        DISK_ALERT_ENV = cfg.notify.environmentFile;
      };
    in
    {
      options.neusis.disk-alert = {
        enable = lib.mkEnableOption "alerts when a mount fills past a threshold";

        mounts = lib.mkOption {
          type = lib.types.attrsOf (lib.types.ints.between 1 100);
          default = {
            "/" = 85;
          };
          example = {
            "/" = 85;
            "/boot" = 60;
          };
          description = "Mount points to watch and the percentage used at which each alerts.";
        };

        interval = lib.mkOption {
          type = lib.types.str;
          default = "15min";
          description = "How often to check, as a systemd time span.";
        };

        homes.limitGB = lib.mkOption {
          type = lib.types.nullOr lib.types.ints.positive;
          default = null;
          example = 100;
          description = ''
            The size past which a home is named in a weekly message, without its caches. `null`
            measures none.
          '';
        };

        notify = {
          environmentFile = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            example = "/run/agenix/autoUpdateNotify";
            description = ''
              Dotenv file with the neusis-notify credentials (`NTFY_TOPIC`,
              optional `NTFY_TOKEN`, `POSTMARK_API_KEY`), typically an agenix
              secret. `null` only logs to the journal.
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
            description = "Sender address (a confirmed Postmark sender). `null` sends no email.";
          };
          emailTo = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Recipients of alert emails.";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        systemd.services.neusis-disk-alert = {
          description = "Alert when a watched mount is nearly full";
          environment = environment // {
            DISK_ALERT_MOUNTS = lib.concatStringsSep " " (
              lib.mapAttrsToList (m: max: "${m}=${toString max}") cfg.mounts
            );
          };
          serviceConfig = {
            Type = "oneshot";
            ExecStart = lib.getExe check;
            StateDirectory = "neusis-disk-alert";
          };
        };
        systemd.timers.neusis-disk-alert = {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnBootSec = "5min";
            OnUnitActiveSec = cfg.interval;
          };
        };

        systemd.services.neusis-home-alert = lib.mkIf (cfg.homes.limitGB != null) {
          description = "Name the homes that are larger than ${toString cfg.homes.limitGB} GB";
          environment = environment // {
            HOMES = "/home";
            HOME_LIMIT_GB = toString cfg.homes.limitGB;
          };
          serviceConfig = {
            Type = "oneshot";
            ExecStart = lib.getExe homes;
            # it reads every file's size, which can wait for whoever is working
            IOSchedulingClass = "idle";
            Nice = 19;
          };
        };
        systemd.timers.neusis-home-alert = lib.mkIf (cfg.homes.limitGB != null) {
          wantedBy = [ "timers.target" ];
          timerConfig = {
            OnCalendar = "Mon 09:00";
            Persistent = true;
          };
        };
      };
    };
}
