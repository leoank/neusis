# Neusis feature: the fleet's metrics hub (anvesana ADR-0028), on ghost001.
#
#   vmagent         scrapes every node's `anvesana monitor` (:9478) over the tailnet, adding a
#                   `machine` label per target, and the phase of any running benchmark
#                   (:9479, job anvesana-bench, down between runs), and writes everything to
#   VictoriaMetrics on 127.0.0.1:8428, a year of samples, read by
#   Grafana         on :3000, tailnet only, with anvesana's dashboards provisioned from the
#                   anvesana flake (dashboards/*.json) against the `victoriametrics` datasource.
#
# metrics-hub-grafana-cloud adds the forward of a keep-list to Grafana Cloud.
#
# Secrets, both random and made by agenix-rekey's generator (`agenix generate`, then
# `agenix rekey -a`; nobody types them):
#   grafanaAdminPassword  Grafana's admin password (48 characters; read it with
#                         `agenix edit` when the admin login is needed).
#   grafanaSecretKey      Grafana's secret_key, which encrypts secrets in its database; NixOS
#                         26.05 has no default. Made once: there is no supported way to rotate
#                         it, so never regenerate it.
{ ... }:
{
  flake.neusis.features.nixos.metrics-hub =
    {
      config,
      inputs,
      lib,
      ...
    }:
    let
      # Nodes running anvesana-monitor, by tailnet name (MagicDNS). ghost001 scrapes itself
      # locally.
      nodes = {
        ghost001 = "127.0.0.1:9478";
        curiosity = "curiosity:9478";
        rogue = "rogue:9478";
      };
    in
    {
      services.victoriametrics = {
        enable = true;
        listenAddress = "127.0.0.1:8428";
        retentionPeriod = "1y";
      };

      services.vmagent = {
        enable = true;
        # metrics-hub-grafana-cloud moves this to the second remote write.
        remoteWrite.url = lib.mkDefault "http://127.0.0.1:8428/api/v1/write";
        # The bench targets are down between runs, which vmagent logged every 5 s per target.
        # It cannot silence one job, and silencing all would hide a node going down, so each
        # failing target is logged at most once an hour, with the count of failures; `up`
        # still records every scrape.
        extraArgs = [ "-promscrape.suppressScrapeErrorsDelay=1h" ];
        prometheusConfig = {
          global.scrape_interval = "15s";
          scrape_configs = [
            {
              job_name = "anvesana";
              static_configs = lib.mapAttrsToList (machine: target: {
                targets = [ target ];
                labels = { inherit machine; };
              }) nodes;
            }
            {
              # `bench run` serves anvesana_bench_phase here only while a run lasts, so
              # these targets are down the rest of the time; finer steps for phase edges.
              job_name = "anvesana-bench";
              scrape_interval = "5s";
              static_configs = lib.mapAttrsToList (machine: target: {
                targets = [ (lib.replaceStrings [ ":9478" ] [ ":9479" ] target) ];
                labels = { inherit machine; };
              }) nodes;
            }
          ];
        };
      };

      age.secrets.grafanaAdminPassword = {
        rekeyFile = ../../secrets/ank/grafanaAdminPassword.age;
        generator.script = "alnum";
        owner = "grafana";
      };
      age.secrets.grafanaSecretKey = {
        rekeyFile = ../../secrets/ank/grafanaSecretKey.age;
        generator.script = "alnum";
        owner = "grafana";
      };
      services.grafana = {
        enable = true;
        settings = {
          server = {
            http_addr = "0.0.0.0";
            http_port = 3000;
          };
          security.admin_password = "$__file{${config.age.secrets.grafanaAdminPassword.path}}";
          security.secret_key = "$__file{${config.age.secrets.grafanaSecretKey.path}}";
          analytics.reporting_enabled = false;
        };
        provision = {
          enable = true;
          datasources.settings.datasources = [
            {
              name = "VictoriaMetrics";
              uid = "victoriametrics";
              type = "prometheus";
              url = "http://127.0.0.1:8428";
              isDefault = true;
            }
          ];
          dashboards.settings.providers = [
            {
              name = "anvesana";
              options.path = "${inputs.anvesana}/dashboards";
            }
          ];
        };
      };
      # Grafana over the tailnet only (not the OCI security list or the public interface).
      networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ 3000 ];
    };
}
