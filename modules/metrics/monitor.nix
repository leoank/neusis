# anvesana's monitoring daemon on a node (anvesana ADR-0022): `neusis.metrics.monitor.enable`.
# `anvesana monitor` serves the node's telemetry on :9478/metrics for the hub's vmagent to
# scrape (hub.nix, anvesana ADR-0028). During a benchmark run, `bench run`'s own monitor serves
# the run's phase on :9479 for anvesana's run-overlay dashboard. On NixOS the ports open on the
# tailnet interface only; macOS leaves its application firewall as it is.
{ inputs, ... }:
{
  flake-file.inputs.anvesana = {
    url = "github:leoank/anvesana";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.systemModules.metrics =
    {
      _class,
      config,
      lib,
      ...
    }:
    {
      imports = [ inputs.anvesana."${_class}Modules".anvesana-monitor ];

      options.neusis.metrics.monitor.enable = lib.mkEnableOption "anvesana's monitoring daemon";

      config = lib.mkIf config.neusis.metrics.monitor.enable (
        {
          services.anvesana-monitor.enable = true;
        }
        // lib.optionalAttrs (_class == "nixos") {
          networking.firewall.interfaces.tailscale0.allowedTCPPorts = [
            9478
            9479
          ];
        }
      );
    };
}
