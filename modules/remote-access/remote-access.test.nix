# Tests for systemModules.remote-access: ssh + eternal
# terminal daemons on both platforms.
{ self, ... }:
{
  tests =
    { t, ... }:
    let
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
      test-darwin = {
        expr = summary (
          t.eval.darwin {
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
          t.eval.nixos {
            modules = [
              self.nixosModules.remote-access
              enabled
            ];
          }
        );
        inherit expected;
      };
    };
}
