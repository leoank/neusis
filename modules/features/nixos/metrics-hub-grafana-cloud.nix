# Neusis feature: forward a keep-list of the metrics hub's series to Grafana Cloud (anvesana
# ADR-0028), so the important ones are visible outside the fleet. Import with metrics-hub.
#
# vmagent's remote-write flags are positional: Grafana Cloud becomes the first remote write
# (the module's own, with basic auth and the keep-list), VictoriaMetrics the second (all
# series, no filter).
#
# Secret (edit with `agenix edit modules/secrets/ank/grafanaCloudPrometheusToken.age`, then
# `agenix rekey`): grafanaCloudPrometheusToken, the Grafana Cloud access policy token with
# metrics:write, one line. The push URL and username are the stack's (Grafana Cloud →
# Prometheus → Details); the ones below are the stack the old monitoring module used.
{ ... }:
{
  flake.neusis.features.nixos.metrics-hub-grafana-cloud =
    { config, pkgs, ... }:
    let
      # Every metric the hub held on 2026-12-03 (ghost001, curiosity, rogue: ~130 series, far
      # under the free tier's 10k), so the cloud dashboards are complete. Still a keep-list:
      # a new machine's or exporter's metrics reach the cloud only once they are named here.
      # anvesana_info (one series per machine) feeds the dashboards' machine variable; without
      # it every panel filters on an empty machine and shows nothing.
      keep = [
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
      keepList = (pkgs.formats.yaml { }).generate "grafana-cloud-keep.yaml" [
        {
          action = "keep";
          source_labels = [ "__name__" ];
          regex = builtins.concatStringsSep "|" keep;
        }
      ];
    in
    {
      age.secrets.grafanaCloudPrometheusToken.rekeyFile = ../../secrets/ank/grafanaCloudPrometheusToken.age;
      services.vmagent = {
        remoteWrite = {
          url = "https://prometheus-prod-56-prod-us-east-2.grafana.net/api/prom/push";
          basicAuthUsername = "2660759";
          basicAuthPasswordFile = config.age.secrets.grafanaCloudPrometheusToken.path;
        };
        extraArgs = [
          # Second remote write: everything into VictoriaMetrics on this host.
          "-remoteWrite.url=http://127.0.0.1:8428/api/v1/write"
          # Relabelling per remote write, in the same order: the keep-list for Grafana Cloud,
          # none for VictoriaMetrics.
          "-remoteWrite.urlRelabelConfig=${keepList},"
        ];
      };
    };
}
