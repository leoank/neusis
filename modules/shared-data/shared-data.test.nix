# Tests for the shared data: who is in its group, and what it waits for. The directories it makes,
# and `neusis data`, are server.vm.nix's.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      cfg = t.eval.inLab {
        access = {
          roles.admin = [
            "login"
            "sudo"
          ];
          roles.member = [
            "login"
            "data"
          ];
          bindings = [
            {
              users = [ "alice" ];
              role = "admin";
            }
            {
              users = [
                "bob"
                "carol"
              ];
              role = "member";
            }
          ];
          forbids = [
            {
              users = [ "carol" ];
              permission = "login";
            }
          ];
        };
        module.neusis.shared-data = {
          enable = true;
          root = "/work";
          group = {
            name = "shared";
            gid = 2000;
          };
          mountPoints = [ "/work/datasets" ];
        };
      };
    in
    {
      test-the-permission-is-the-group-and-a-closed-account-keeps-it = {
        expr = lib.genAttrs [ "alice" "bob" "carol" ] (
          u: lib.elem "shared" cfg.users.users.${u}.extraGroups
        );
        expected = {
          alice = false;
          bob = true;
          carol = true;
        };
      };

      test-waits-for-its-file-systems = {
        expr = {
          inherit (cfg.systemd.services.neusis-shared-data.unitConfig)
            RequiresMountsFor
            AssertPathIsMountPoint
            ;
          gid = cfg.users.groups.shared.gid;
        };
        expected = {
          RequiresMountsFor = [ "/work" ];
          AssertPathIsMountPoint = [ "/work/datasets" ];
          gid = 2000;
        };
      };
    };
}
