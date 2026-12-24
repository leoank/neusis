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
      test-ipmi-without-sudo-is-refused = {
        expr = t.failedAssertions (
          t.eval.inLab {
            access = {
              roles.admin = [
                "login"
                "sudo"
                "ipmi"
              ];
              roles.member = [
                "login"
                "ipmi"
              ];
              bindings = [
                {
                  users = [ "alice" ];
                  role = "admin";
                }
                {
                  users = [ "bob" ];
                  role = "member";
                }
              ];
            };
            module.neusis.ipmi.enable = true;
          }
        );
        expected = [
          "neusis.ipmi: `ipmi` without `sudo` on `fixture`: bob. Who has the management controller can become root, so give them `sudo` too, or neither"
        ];
      };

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
