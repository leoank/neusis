# The board's management controller from the machine itself: `ipmitool`, and the device for who
# holds the permission `ipmi`. With it one can add an administrator to the controller, and through its
# remote console start the machine into a root shell, so like `virt` it goes only with `sudo`.
{ self, ... }:
{
  flake.nixosModules.ipmi =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      accounts = if config.neusis.lab == null then [ ] else config.neusis.lab.accounts;
      notAdmins = lib.filter (
        a: lib.elem "ipmi" a.permissions && !(lib.elem "sudo" a.permissions)
      ) accounts;
    in
    {
      imports = [ self.nixosModules.accounts ];

      options.neusis.ipmi.enable = lib.mkEnableOption "ipmitool, and the IPMI device for the holders of `ipmi`";

      config = lib.mkMerge [
        {
          neusis.access.permissions.ipmi = {
            description = "talk to the board's management controller (as good as root, so only with `sudo`)";
            groups = [ "ipmiusers" ];
          };
        }
        (lib.mkIf config.neusis.ipmi.enable {
          assertions = [
            {
              assertion = notAdmins == [ ];
              message = "neusis.ipmi: `ipmi` without `sudo` on `${config.networking.hostName}`: ${
                lib.concatMapStringsSep ", " (a: a.name) notAdmins
              }. Who has the management controller can become root, so give them `sudo` too, or neither";
            }
          ];
          environment.systemPackages = [ pkgs.ipmitool ];
          users.groups.ipmiusers = { };
          services.udev.extraRules = ''
            KERNEL=="ipmi*", MODE="0660", GROUP="ipmiusers"
          '';
        })
      ];
    };
}
