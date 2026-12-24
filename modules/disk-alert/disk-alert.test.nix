# Tests for nixosModules.disk-alert (disk-alert/disk-alert.nix): a
# oneshot service on a timer, configured through its environment; on Darwin
# enabling it fails an assertion instead of doing nothing.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let

      nixosWith =
        extra:
        t.eval.nixos {
          modules = [
            self.nixosModules.disk-alert
            {
              networking.hostName = "fixture";
              neusis.disk-alert = {
                enable = true;
              }
              // extra;
            }
          ];
        };

      nixos = nixosWith {
        mounts = {
          "/" = 85;
          "/boot" = 60;
        };
        notify = {
          environmentFile = "/run/agenix/notify";
          emailFrom = "bot@example.org";
          emailTo = [
            "a@example.org"
            "b@example.org"
          ];
        };
      };
      unit = nixos.systemd.services.neusis-disk-alert;
    in
    {
      test-checks-every-mount-on-a-timer = {
        expr = {
          inherit (unit.environment)
            DISK_ALERT_MOUNTS
            DISK_ALERT_HOST
            DISK_ALERT_ENV
            NTFY_URL
            ALERT_FROM
            ALERT_TO
            ;
          type = unit.serviceConfig.Type;
          exec = lib.hasSuffix "/bin/neusis-disk-alert" unit.serviceConfig.ExecStart;
          state = unit.serviceConfig.StateDirectory;
          timer = nixos.systemd.timers.neusis-disk-alert.timerConfig;
          timerWantedBy = nixos.systemd.timers.neusis-disk-alert.wantedBy;
          failed = t.failedAssertions nixos;
        };
        expected = {
          DISK_ALERT_MOUNTS = "/=85 /boot=60";
          DISK_ALERT_HOST = "fixture";
          DISK_ALERT_ENV = "/run/agenix/notify";
          NTFY_URL = "https://ntfy.sh";
          ALERT_FROM = "bot@example.org";
          ALERT_TO = "a@example.org,b@example.org";
          type = "oneshot";
          exec = true;
          state = "neusis-disk-alert";
          timer = {
            OnBootSec = "5min";
            OnUnitActiveSec = "15min";
          };
          timerWantedBy = [ "timers.target" ];
          failed = [ ];
        };
      };

      # Without credentials it only logs: no DISK_ALERT_ENV for the script to use.
      test-defaults-watch-root-and-only-log = {
        expr =
          let
            env = (nixosWith { }).systemd.services.neusis-disk-alert.environment;
          in
          {
            mounts = env.DISK_ALERT_MOUNTS;
            credentials = env ? DISK_ALERT_ENV;
          };
        expected = {
          mounts = "/=85";
          credentials = false;
        };
      };

      test-homes-are-measured-weekly-when-there-is-a-limit = {
        expr =
          let
            with' = nixosWith { homes.limitGB = 100; };
          in
          {
            limit = with'.systemd.services.neusis-home-alert.environment.HOME_LIMIT_GB;
            when = with'.systemd.timers.neusis-home-alert.timerConfig.OnCalendar;
            without = nixos.systemd.services ? neusis-home-alert;
          };
        expected = {
          limit = "100";
          when = "Mon 09:00";
          without = false;
        };
      };

      test-disabled-defines-no-unit = {
        expr =
          let
            off = t.eval.nixos { modules = [ self.nixosModules.disk-alert ]; };
          in
          {
            service = off.systemd.services ? neusis-disk-alert;
            timer = off.systemd.timers ? neusis-disk-alert;
          };
        expected = {
          service = false;
          timer = false;
        };
      };

      test-there-is-no-darwin-module = {
        expr = self.darwinModules ? disk-alert;
        expected = false;
      };

      test-darwin-refuses-the-nixos-module = {
        expr = (t.eval.darwin { modules = [ self.nixosModules.disk-alert ]; }).system.stateVersion;
        expectedError.msg = "class";
      };
    };
}
