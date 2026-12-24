# The board's management controller from the machine itself: `ipmitool`, and the device for who
# holds the permission `ipmi` (they can also power the machine off and change the controller's
# users with it).
{ self, ... }:
{
  flake.nixosModules.ipmi =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ self.nixosModules.accounts ];

      options.neusis.ipmi.enable = lib.mkEnableOption "ipmitool, and the IPMI device for the holders of `ipmi`";

      config = lib.mkMerge [
        {
          neusis.access.permissions.ipmi = {
            description = "talk to the board's management controller, which can also cut the power";
            groups = [ "ipmiusers" ];
          };
        }
        (lib.mkIf config.neusis.ipmi.enable {
          environment.systemPackages = [ pkgs.ipmitool ];
          users.groups.ipmiusers = { };
          services.udev.extraRules = ''
            KERNEL=="ipmi*", MODE="0660", GROUP="ipmiusers"
          '';
        })
      ];
    };
}
