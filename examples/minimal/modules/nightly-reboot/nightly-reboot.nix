# A capability kept in the fleet: the shape neusis's own have, so it could move there as it is.
# Listed in `flake.neusis.modules`, it is imported into every NixOS machine and must change
# nothing until it is enabled, which the harness tests with no case written.
{
  flake.neusis.modules.nixos.nightly-reboot =
    { config, lib, ... }:
    let
      cfg = config.neusis.nightly-reboot;
    in
    {
      options.neusis.nightly-reboot = {
        enable = lib.mkEnableOption "a reboot every night";
        at = lib.mkOption {
          type = lib.types.str;
          default = "04:00";
          description = "When, as a systemd calendar time.";
        };
      };

      config = lib.mkIf cfg.enable {
        systemd.services.nightly-reboot = {
          description = "Reboot, as every night";
          startAt = cfg.at;
          serviceConfig.Type = "oneshot";
          script = "systemctl --no-block reboot";
        };
      };
    };
}
