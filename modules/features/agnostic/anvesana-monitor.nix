# Neusis feature: anvesana's monitoring daemon on a node (anvesana ADR-0022). `anvesana
# monitor` serves the node's telemetry on :9478/metrics for vmagent on ghost001 to scrape
# (metrics-hub, anvesana ADR-0028). During a benchmark run, `bench run`'s own monitor serves
# the run's phase on :9479 for anvesana's run-overlay dashboard. The module comes from the anvesana flake: a machine imports
# `inputs.anvesana.nixosModules.anvesana-monitor` or `inputs.anvesana.darwinModules.
# anvesana-monitor`, then this. On NixOS the port opens on the tailnet interface only; macOS
# leaves its application firewall as it is.
{ ... }:
{
  flake.neusis.features.agnostic.anvesana-monitor =
    { lib, options, ... }:
    {
      config = lib.mkMerge [
        { services.anvesana-monitor.enable = true; }
        (lib.optionalAttrs (options ? systemd) {
          networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 9478 9479 ];
        })
      ];
    };
}
