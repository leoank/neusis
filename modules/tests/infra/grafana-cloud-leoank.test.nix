# Tests for the `grafana-cloud-leoank` stack (modules/infra/grafana-cloud-leoank.nix): the
# existing stack adopted and never destroyed, a metrics:write token for the hub's forward as a
# sensitive output, anvesana's dashboards pointed at the stack's Prometheus, the validate
# check.
{ self, ... }:
{
  perSystem =
    { config, system, ... }:
    let
      stack = config.terranix.terranixConfigurations.grafana-cloud-leoank;
      tf = stack.result.terraformConfiguration.config;
      s = tf.resource.grafana_cloud_stack.this;
    in
    {
      tests.infra-grafana-cloud-leoank = {
        test-stack-adopted-and-protected = {
          expr = {
            workdir = stack.workdir;
            imported = map (i: { inherit (i) to provider; }) tf.import;
            importId = (builtins.head tf.import).id == s.slug;
            # the stack's own name, so adopting it changes nothing
            name = s.name;
            # no read of the stack's Grafana at plan time (its token is made by the apply)
            noLookup = !(tf ? data && tf.data ? grafana_data_source);
            deleteProtection = s.delete_protection;
            preventDestroy = s.lifecycle.prevent_destroy;
            providers = map (p: p.alias) tf.provider.grafana;
            encrypted = tf.terraform.encryption.state.enforced;
            check = self.checks.${system} ? tofu-validate-grafana-cloud-leoank;
          };
          expected = {
            workdir = "infra/grafana-cloud-leoank";
            imported = [
              {
                to = "grafana_cloud_stack.this";
                provider = "grafana.cloud";
              }
            ];
            importId = true;
            name = "leoank.grafana.net";
            noLookup = true;
            deleteProtection = true;
            preventDestroy = true;
            providers = [
              "cloud"
              "stack"
            ];
            encrypted = true;
            check = true;
          };
        };

        # The forward's token: write-only, scoped to this stack, out as a sensitive output.
        test-metrics-write-token = {
          expr = {
            scopes = tf.resource.grafana_cloud_access_policy.metrics_write.scopes;
            realm = (builtins.head tf.resource.grafana_cloud_access_policy.metrics_write.realm).type;
            sensitive = tf.output.metrics_write_token.sensitive;
            outputs = builtins.attrNames tf.output;
          };
          expected = {
            scopes = [ "metrics:write" ];
            realm = "stack";
            sensitive = true;
            outputs = [
              "metrics_write_token"
              "prometheus_remote_write_endpoint"
              "prometheus_user_id"
            ];
          };
        };

        # anvesana's dashboards in the stack's Grafana, their `victoriametrics` datasource uid
        # replaced by the stack's Prometheus at plan time.
        test-dashboards = {
          expr = {
            names = builtins.attrNames tf.resource.grafana_dashboard;
            provider = tf.resource.grafana_dashboard.node_health.provider;
            rewritesUid =
              builtins.match ".*replace\\(file\\(.*node-health.json.*victoriametrics.*grafanacloud-prom.*" tf.resource.grafana_dashboard.node_health.config_json
              != null;
          };
          expected = {
            names = [
              "node_health"
              "run_overlay"
            ];
            provider = "grafana.stack";
            rewritesUid = true;
          };
        };
      };
    };
}
