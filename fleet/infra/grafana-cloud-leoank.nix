# Stack `grafana-cloud-leoank`: the fleet's Grafana Cloud (ADR-0026) through terranix, with
# cloud/terranix/grafana-cloud.nix: the existing stack the v1 monitoring module pushed to
# (adopted, not created), the metrics:write token the hub's vmagent on ghost001 forwards with,
# and anvesana's dashboards in the stack's Grafana.
#
#   nix run .#grafana-cloud-leoank.plan / .apply
#   nix run .#grafana-cloud-leoank.terraform -- output -raw metrics_write_token > /tmp/t \
#     && agenix edit -i /tmp/t fleet/secrets/ank/grafanaCloudPrometheusToken.age && rm -f /tmp/t
#   agenix rekey -a
#
# Needs TF_VAR_grafana_cloud_access_policy_token in the operator's tf.env: a Cloud access
# policy token (Grafana Cloud → Administration → Access policies) with stacks,
# accesspolicies and stack-service-accounts read and write. Working dir
# infra/grafana-cloud-leoank (encrypted state committed there).
{ self, inputs, ... }:
{
  perSystem =
    { config, pkgs, ... }:
    {
      checks.tofu-validate-grafana-cloud-leoank = self.neusis.lib.cloud.mkValidateCheck {
        inherit pkgs;
        name = "grafana-cloud-leoank";
        modules = config.terranix.terranixConfigurations.grafana-cloud-leoank.modules;
      };

      terranix.terranixConfigurations.grafana-cloud-leoank.modules = with self.terranixModules; [
        state-encryption
        grafana-cloud
        {
          neusis.grafanaCloud = {
            stack = {
              # leoank.grafana.net: the stack the v1 monitoring module pushed to (Prometheus
              # user 2660759 on prometheus-prod-56-prod-us-east-2).
              slug = "leoank";
              name = "leoank.grafana.net";
              import = true;
            };
            metricsWriteTokenName = "neusis-metrics-write-ghost001";
            dashboards = {
              node-health = "${inputs.anvesana}/dashboards/node-health.json";
              run-overlay = "${inputs.anvesana}/dashboards/run-overlay.json";
            };
          };
        }
      ];
    };
}
