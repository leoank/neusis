# Tests for systemModules.remote-access: ssh + eternal
# terminal daemons on both platforms.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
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
      # at boot launchd starts it before the store is mounted
      test-darwin-server-waits-for-the-store = {
        expr =
          let
            args =
              (t.eval.darwin {
                modules = [
                  self.darwinModules.remote-access
                  enabled
                ];
              }).launchd.daemons.eternal-terminal.serviceConfig.ProgramArguments;
          in
          {
            wrapper = lib.take 3 args;
            program = baseNameOf (builtins.unsafeDiscardStringContext (lib.elemAt args 3));
            count = lib.length args;
          };
        expected = {
          wrapper = [
            "/bin/sh"
            "-c"
            ''/bin/wait4path /nix/store && exec "$0" "$@"''
          ];
          program = "etserver";
          count = 5;
        };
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
