# Tests for systemModules.remote-access: ssh + eternal
# terminal daemons on both platforms.
{ self, ... }:
{
  perSystem =
    { ... }:
    let
      t = self.neusis.lib.tests;
      enabled.neusis.remote-access.enable = true;
      summary = cfg: {
        ssh = cfg.services.openssh.enable;
        et = cfg.services.eternal-terminal.enable;
        failed = t.failedAssertions cfg;
      };
      expected = {
        ssh = true;
        et = true;
        failed = [ ];
      };
    in
    {
      tests.remote-access = {
        test-darwin = {
          expr = summary (
            t.evalDarwin {
              modules = [
                self.darwinModules.remote-access
                enabled
              ];
            }
          );
          inherit expected;
        };
        test-nixos = {
          expr = summary (
            t.evalNixos {
              modules = [
                self.nixosModules.remote-access
                enabled
              ];
            }
          );
          inherit expected;
        };
      };
    };
}
