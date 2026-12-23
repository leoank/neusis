# The group "nightly-reboot/nightly-reboot": `nix run .#neusis-test`.
{ self, ... }:
{
  tests =
    { t, ... }:
    let
      reboot =
        modules: (t.eval.nixos { modules = [ self.neusis.modules.nixos.nightly-reboot ] ++ modules; });
    in
    {
      test-reboots-at-the-time-given = {
        expr =
          (reboot [
            {
              neusis.nightly-reboot = {
                enable = true;
                at = "05:15";
              };
            }
          ]).systemd.services.nightly-reboot.startAt;
        expected = [ "05:15" ];
      };

      # the machine as the fleet builds it
      test-the-box-reboots-at-half-past-four = {
        expr = self.nixosConfigurations.box.config.systemd.timers.nightly-reboot.timerConfig.OnCalendar;
        expected = [ "04:30" ];
      };
    };
}
