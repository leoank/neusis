# Tests for the ipmi capability: the device is its group's, and the group is the permission's.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      cfg = t.eval.nixos {
        modules = [
          self.nixosModules.ipmi
          { neusis.ipmi.enable = true; }
        ];
      };
    in
    {
      test-the-device-is-the-permissions = {
        expr = {
          groups = cfg.neusis.access.permissions.ipmi.groups;
          exists = cfg.users.groups ? ipmiusers;
          rule = lib.hasInfix ''KERNEL=="ipmi*", MODE="0660", GROUP="ipmiusers"'' cfg.services.udev.extraRules;
          tool = t.hasPkg "ipmitool" cfg.environment.systemPackages;
        };
        expected = {
          groups = [ "ipmiusers" ];
          exists = true;
          rule = true;
          tool = true;
        };
      };
    };
}
