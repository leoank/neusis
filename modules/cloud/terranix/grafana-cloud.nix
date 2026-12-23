# Grafana Cloud for the fleet's metrics (ADR-0026): the stack, a metrics:write access policy and
# token for the hub's vmagent, and dashboards in the stack's Grafana.
#
#   neusis.grafanaCloud = {
#     stack = { slug = "<slug>"; import = true; };     # adopt an existing stack
#     dashboards.node-health = "${inputs.anvesana}/dashboards/node-health.json";
#   };
#
# Two provider configurations:
#   grafana.cloud  the Cloud API, with the operator's access policy token
#                  (TF_VAR_grafana_cloud_access_policy_token from tf.env; scopes stacks,
#                  accesspolicies and stack-service-accounts, read and write)
#   grafana.stack  the stack's own Grafana, with a service account token this module makes
#
# Outputs: `metrics_write_token` (sensitive; into the agenix secret
# grafanaCloudPrometheusToken), `prometheus_remote_write_endpoint` and `prometheus_user_id`
# (the vmagent remote write's URL and user).
#
# The dashboards are written for a Prometheus datasource with uid `victoriametrics` (the hub's);
# each is uploaded with that uid replaced by the stack's own Prometheus datasource
# (`grafanacloud-<slug>-prom`, uid `prometheusDatasourceUid`). Nothing reads the stack's Grafana
# at plan time: its provider's token is created by the same apply. The stack only holds what the hub forwards (its keep-list), so
# panels on other series stay empty here.
{ ... }:
{
  flake.terranixModules.grafana-cloud =
    { config, lib, ... }:
    let
      cfg = config.neusis.grafanaCloud;
      ref = lib.tf.ref;
      stack = "grafana_cloud_stack.this";
      tfName = lib.replaceStrings [ "." "-" ] [ "_" "_" ];
      # `file()` rather than the JSON inline: a dashboard's own `${var}` would otherwise be read
      # as Terraform interpolation.
      dashboardJson =
        path:
        "\${replace(file(\"${path}\"), \"\\\"victoriametrics\\\"\", \"\\\"${cfg.prometheusDatasourceUid}\\\"\")}";
    in
    {
      options.neusis.grafanaCloud = {
        stack = {
          slug = lib.mkOption {
            type = lib.types.str;
            description = "The stack's slug (`<slug>.grafana.net`).";
          };
          name = lib.mkOption {
            type = lib.types.str;
            default = cfg.stack.slug;
            defaultText = lib.literalExpression "stack.slug";
            description = "The stack's name.";
          };
          region = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            example = "prod-us-east-0";
            description = "Region slug for a new stack; an imported one keeps its own.";
          };
          import = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "The stack exists already: adopt it into the state rather than create it.";
          };
        };
        prometheusDatasourceUid = lib.mkOption {
          type = lib.types.str;
          default = "grafanacloud-prom";
          description = ''
            The uid of the stack's own Prometheus datasource (`grafanacloud-<slug>-prom`), which
            the dashboards are pointed at. A constant, not a lookup: reading it would need the
            stack's Grafana provider, whose token this stack creates, so a first plan could not.
          '';
        };
        metricsWriteTokenName = lib.mkOption {
          type = lib.types.str;
          default = "neusis-metrics-write";
          description = "The metrics:write token's name in Grafana Cloud; a new name makes a new token.";
        };
        dashboards = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
          description = "Dashboard JSON files by name, uploaded to the stack's Grafana (folder `anvesana`).";
        };
      };

      config = {
        terraform.required_providers.grafana.source = "grafana/grafana";

        variable.grafana_cloud_access_policy_token = {
          type = "string";
          sensitive = true;
        };

        provider.grafana = [
          {
            alias = "cloud";
            cloud_access_policy_token = ref "var.grafana_cloud_access_policy_token";
          }
          {
            alias = "stack";
            url = ref "${stack}.url";
            auth = ref "grafana_cloud_stack_service_account_token.neusis.key";
          }
        ];

        import = lib.optional cfg.stack.import {
          to = stack;
          id = cfg.stack.slug;
          provider = "grafana.cloud";
        };

        resource.grafana_cloud_stack.this = {
          provider = "grafana.cloud";
          inherit (cfg.stack) name slug;
          region_slug = cfg.stack.region;
          delete_protection = true;
          # Its metrics are the fleet's history: never replaced or destroyed from here, and an
          # imported stack's descriptive fields left as they are.
          lifecycle = {
            prevent_destroy = true;
            ignore_changes = [
              "region_slug"
              "description"
              "labels"
              "url"
            ];
          };
        };

        resource.grafana_cloud_access_policy.metrics_write = {
          provider = "grafana.cloud";
          region = ref "${stack}.region_slug";
          name = "neusis-metrics-write";
          display_name = "neusis: the metrics hub's vmagent";
          scopes = [ "metrics:write" ];
          realm = [
            {
              type = "stack";
              identifier = ref "${stack}.id";
            }
          ];
        };
        resource.grafana_cloud_access_policy_token.metrics_write = {
          provider = "grafana.cloud";
          region = ref "${stack}.region_slug";
          access_policy_id = ref "grafana_cloud_access_policy.metrics_write.policy_id";
          name = cfg.metricsWriteTokenName;
        };

        resource.grafana_cloud_stack_service_account.neusis = {
          provider = "grafana.cloud";
          stack_slug = ref "${stack}.slug";
          name = "neusis-terranix";
          role = "Admin";
        };
        resource.grafana_cloud_stack_service_account_token.neusis = {
          provider = "grafana.cloud";
          stack_slug = ref "${stack}.slug";
          name = "neusis-terranix";
          service_account_id = ref "grafana_cloud_stack_service_account.neusis.id";
        };

        resource.grafana_folder = lib.mkIf (cfg.dashboards != { }) {
          anvesana = {
            provider = "grafana.stack";
            title = "anvesana";
          };
        };
        resource.grafana_dashboard = lib.mapAttrs' (
          name: path:
          lib.nameValuePair (tfName name) {
            provider = "grafana.stack";
            folder = ref "grafana_folder.anvesana.uid";
            config_json = dashboardJson path;
            overwrite = true;
          }
        ) cfg.dashboards;

        output.metrics_write_token = {
          value = ref "grafana_cloud_access_policy_token.metrics_write.token";
          sensitive = true;
        };
        output.prometheus_remote_write_endpoint.value = ref "${stack}.prometheus_remote_write_endpoint";
        output.prometheus_user_id.value = ref "${stack}.prometheus_user_id";
      };
    };
}
