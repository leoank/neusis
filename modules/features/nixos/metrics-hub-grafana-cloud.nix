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
      # The series worth having outside the fleet: node up, the hottest temperature, CPU
      # clocks, GPU power, temperature and throttle reasons, AC and battery, NVML state.
      keep = [
        "up"
        "anvesana_temperature_max_celsius"
        "anvesana_cpu_frequency_hertz"
        "anvesana_gpu_power_watts"
        "anvesana_gpu_temperature_celsius"
        "anvesana_gpu_clock_event_reasons"
        "anvesana_ac_online"
        "anvesana_battery_power_watts"
        "anvesana_nvml_up"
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
