# Tests for neusis.metrics.monitor: the
# daemon runs on both platforms, serving :9478, and on NixOS the port is open on the tailnet
# interface only.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      enabled.neusis.metrics.monitor.enable = true;
      nixos = t.evalNixos {
        system = "aarch64-linux";
        modules = [
          self.nixosModules.metrics
          enabled
        ];
      };
      darwin = t.evalDarwin {
        modules = [
          self.darwinModules.metrics
          enabled
        ];
      };
    in
    {
      tests.metrics-monitor = {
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
            args = lib.drop 1 darwin.launchd.daemons.anvesana-monitor.serviceConfig.ProgramArguments;
            user = darwin.launchd.daemons.anvesana-monitor.serviceConfig.UserName;
          };
          expected = {
            on = true;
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
    };
}
