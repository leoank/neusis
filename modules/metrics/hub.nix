# A fleet's metrics hub (ADR-0026, anvesana ADR-0028): `neusis.metrics.hub`, NixOS.
#
#   vmagent         scrapes every node's `anvesana monitor` (:9478) over the tailnet, adding a
#                   `machine` label per target, and the phase of any running benchmark
#                   (:9479, job anvesana-bench, down between runs), and writes everything to
#   VictoriaMetrics on 127.0.0.1:8428, a year of samples, read by
#   Grafana         on :3000, tailnet only, with anvesana's dashboards provisioned from the
#                   anvesana flake (dashboards/*.json) against the `victoriametrics` datasource.
#
# `servers` adds the exporters of machines that run them (exporters.nix), and `logs` a Loki that
# they send their journals to (hub-logs.nix, journal.nix).
#
# `grafanaCloud` (grafana-cloud.nix) adds the forward of a keep-list to Grafana Cloud.
{ inputs, ... }:
{
  flake.nixosModules.metrics =
    { config, lib, ... }:
    let
      cfg = config.neusis.metrics.hub;
    in
    {
      options.neusis.metrics.hub = {
        enable = lib.mkEnableOption "the fleet's metrics hub: vmagent, VictoriaMetrics and Grafana";

        nodes = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
          example = {
            hub = "127.0.0.1:9478";
            laptop = "laptop:9478";
          };
          description = ''
            The machines running `neusis.metrics.monitor`, by the name their series carry as
            `machine`, each with the address of its port 9478.
          '';
        };

        adminPasswordFile = lib.mkOption {
          type = lib.types.str;
          example = "/run/agenix/grafanaAdminPassword";
          description = "File with Grafana's admin password, readable by `grafana`.";
        };

        secretKeyFile = lib.mkOption {
          type = lib.types.str;
          example = "/run/agenix/grafanaSecretKey";
          description = ''
            File with Grafana's `secret_key`, which encrypts secrets in its database, readable
            by `grafana`. There is no supported way to rotate it: make it once.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        services.victoriametrics = {
          enable = true;
          listenAddress = "127.0.0.1:8428";
          retentionPeriod = "1y";
        };

        services.vmagent = {
          enable = true;
          # grafanaCloud (grafana-cloud.nix) moves this to the second remote write.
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
                }) cfg.nodes;
              }
              {
                # `bench run` serves anvesana_bench_phase here only while a run lasts, so
                # these targets are down the rest of the time; finer steps for phase edges.
                job_name = "anvesana-bench";
                scrape_interval = "5s";
                static_configs = lib.mapAttrsToList (machine: target: {
                  targets = [ (lib.replaceStrings [ ":9478" ] [ ":9479" ] target) ];
                  labels = { inherit machine; };
                }) cfg.nodes;
              }
            ];
          };
        };
        services.grafana = {
          enable = true;
          settings = {
            server = {
              http_addr = "0.0.0.0";
              http_port = 3000;
            };
            security.admin_password = "$__file{${cfg.adminPasswordFile}}";
            security.secret_key = "$__file{${cfg.secretKeyFile}}";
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
    };
}
