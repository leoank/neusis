# Tests for the base of a shared server.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      eval =
        extra:
        t.eval.nixos {
          modules = [
            self.nixosModules.default
            {
              networking.hostId = "deadbeef";
              neusis.server.enable = true;
            }
            extra
          ];
        };
      # the commands wheel runs without a password
      free =
        cfg:
        map (c: baseNameOf (lib.head (lib.splitString " " c.command))) (
          lib.filter (c: lib.elem "NOPASSWD" (c.options or [ ])) (
            lib.concatMap (r: lib.filter lib.isAttrs r.commands) cfg.security.sudo.extraRules
          )
        );
    in
    {
      test-never-sleeps-and-lets-in-keys-only = {
        expr =
          let
            cfg = eval { };
          in
          {
            sleep = map (n: cfg.systemd.targets.${n}.enable) [
              "sleep"
              "suspend"
              "hibernate"
              "hybrid-sleep"
            ];
            inherit (cfg.services.openssh.settings)
              PermitRootLogin
              PasswordAuthentication
              KbdInteractiveAuthentication
              GatewayPorts
              X11Forwarding
              ;
            open = cfg.networking.firewall.allowedTCPPorts;
            firewall = cfg.networking.firewall.enable;
            free = free cfg;
            failed = t.failedAssertions cfg;
          };
        expected = {
          sleep = [
            false
            false
            false
            false
          ];
          PermitRootLogin = "no";
          PasswordAuthentication = false;
          KbdInteractiveAuthentication = false;
          GatewayPorts = "no";
          X11Forwarding = true;
          open = [ 22 ];
          firewall = true;
          free = [ ];
          failed = [ ];
        };
      };

      test-diagnostics-without-a-password-are-of-what-the-machine-has = {
        expr =
          let
            of =
              extra: free (eval (lib.recursiveUpdate { neusis.server.passwordlessDiagnostics = true; } extra));
          in
          {
            plain = lib.elem "journalctl" (of { }) && !(lib.elem "zpool" (of { }));
            zfs = lib.elem "zpool" (of {
              neusis.zfs.enable = true;
            });
            # what writes to a pool is never among them
            bare = lib.filter (c: lib.hasSuffix "/zfs" c.command || lib.hasSuffix "/zpool" c.command) (
              lib.concatMap (r: lib.filter lib.isAttrs r.commands)
                (eval {
                  neusis.server.passwordlessDiagnostics = true;
                  neusis.zfs.enable = true;
                }).security.sudo.extraRules
            );
          };
        expected = {
          plain = true;
          zfs = true;
          bare = [ ];
        };
      };
    };
}
