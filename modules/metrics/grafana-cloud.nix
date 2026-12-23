# `neusis.metrics.hub.grafanaCloud`: forward a keep-list of the hub's series to Grafana Cloud
# (anvesana ADR-0028), so the important ones are visible outside the fleet.
#
# vmagent's remote-write flags are positional: Grafana Cloud becomes the first remote write
# (the module's own, with basic auth and the keep-list), VictoriaMetrics the second (all
# series, no filter).
{ ... }:
{
  flake.nixosModules.metrics =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.metrics.hub.grafanaCloud;
      keepList = (pkgs.formats.yaml { }).generate "grafana-cloud-keep.yaml" [
        {
          action = "keep";
          source_labels = [ "__name__" ];
          regex = builtins.concatStringsSep "|" cfg.keep;
        }
      ];
    in
    {
      options.neusis.metrics.hub.grafanaCloud = {
        enable = lib.mkEnableOption "the forward of the hub's kept series to Grafana Cloud";

        url = lib.mkOption {
          type = lib.types.str;
          example = "https://prometheus-prod-….grafana.net/api/prom/push";
          description = "The stack's push URL (Grafana Cloud → Prometheus → Details).";
        };

        username = lib.mkOption {
          type = lib.types.str;
          description = "The stack's Prometheus username, a number.";
        };

        tokenFile = lib.mkOption {
          type = lib.types.str;
          example = "/run/agenix/grafanaCloudPrometheusToken";
          description = "File with an access policy token that has metrics:write, one line.";
        };

        keep = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          description = ''
            The metrics forwarded. The default is every metric anvesana's monitor and vmagent
            made for three machines on 2026-12-03, about 130 series, far under the free tier's
            10k. Still a keep-list: a new exporter's metrics reach the cloud only once named.
          '';
          # anvesana_info (one series per machine) feeds the dashboards' machine variable;
          # without it every panel filters on an empty machine and shows nothing.
          default = [
            "up"
            "anvesana_info"
            "anvesana_sampler_duration_seconds"
            # CPU, memory
            "anvesana_cpu_frequency_hertz"
            "anvesana_cpu_utilization_ratio"
            "anvesana_memory_bytes"
            # temperatures, fans, power
            "anvesana_temperature_celsius"
            "anvesana_temperature_max_celsius"
            "anvesana_fan_speed"
            "anvesana_power_watts"
            "anvesana_ac_online"
            "anvesana_battery_power_watts"
            "anvesana_battery_capacity_ratio"
            # GPU (NVML)
            "anvesana_nvml_up"
            "anvesana_gpu_utilization_ratio"
            "anvesana_gpu_clock_hertz"
            "anvesana_gpu_clock_event_reasons"
            "anvesana_gpu_power_watts"
            "anvesana_gpu_temperature_celsius"
            # `bench run` phases, served only while a run lasts (the run-overlay dashboard)
            "anvesana_bench_phase"
            # vmagent's own per-target scrape series
            "scrape_duration_seconds"
            "scrape_response_size_bytes"
            "scrape_samples_post_metric_relabeling"
            "scrape_samples_scraped"
            "scrape_series_added"
            "scrape_timeout_seconds"
          ];
        };
      };

      config = lib.mkIf (config.neusis.metrics.hub.enable && cfg.enable) {
        services.vmagent = {
          remoteWrite = {
            url = cfg.url;
            basicAuthUsername = cfg.username;
            basicAuthPasswordFile = cfg.tokenFile;
          };
          # the remote-write flags are positional, first Grafana Cloud's (above), then these
          extraArgs = lib.mkBefore [
            # Second remote write: everything into VictoriaMetrics on this host.
            "-remoteWrite.url=http://127.0.0.1:8428/api/v1/write"
            # Relabelling per remote write, in the same order: the keep-list for Grafana Cloud,
            # none for VictoriaMetrics.
            "-remoteWrite.urlRelabelConfig=${keepList},"
          ];
        };
      };
    };
}
