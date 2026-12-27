# Tests for neusis.metrics.monitor: the
# daemon runs on both platforms, serving :9478, and on NixOS the port is open on the tailnet
# interface only.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      enabled.neusis.metrics.monitor.enable = true;
      nixos = t.eval.nixos {
        system = "aarch64-linux";
        modules = [
          self.nixosModules.metrics
          enabled
        ];
      };
      darwin = t.eval.darwin {
        modules = [
          self.darwinModules.metrics
          enabled
        ];
      };
    in
    {
      test-nixos = {
        expr = {
          on = nixos.services.anvesana-monitor.enable;
          listens = lib.hasInfix "--listen 0.0.0.0:9478" nixos.systemd.services.anvesana-monitor.serviceConfig.ExecStart;
          tailnetPorts = nixos.networking.firewall.interfaces.tailscale0.allowedTCPPorts;
          publicPorts = lib.elem 9478 nixos.networking.firewall.allowedTCPPorts;
          failed = t.failedAssertions nixos;
        };
        expected = {
          on = true;
          listens = true;
          tailnetPorts = [
            9478
            9479
          ];
          publicPorts = false;
          failed = [ ];
        };
      };
      test-darwin = {
        expr = {
          on = darwin.services.anvesana-monitor.enable;
          # at boot launchd starts it before the store is mounted
          wrapper = lib.take 3 darwin.launchd.daemons.anvesana-monitor.serviceConfig.ProgramArguments;
          args = lib.drop 4 darwin.launchd.daemons.anvesana-monitor.serviceConfig.ProgramArguments;
          user = darwin.launchd.daemons.anvesana-monitor.serviceConfig.UserName;
        };
        expected = {
          on = true;
          wrapper = [
            "/bin/sh"
            "-c"
            ''/bin/wait4path /nix/store && exec "$0" "$@"''
          ];
          args = [
            "monitor"
            "--listen"
            "0.0.0.0:9478"
            "--interval"
            "5"
          ];
          user = "nobody";
        };
      };
    };
}
