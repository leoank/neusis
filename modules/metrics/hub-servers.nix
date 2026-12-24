# The hub's scrape of the servers that run `neusis.metrics.exporters`: a job per exporter, and a
# dashboard for the machine and one for its GPUs. Part of `neusis.metrics.hub` (hub.nix).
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
      cfg = config.neusis.metrics.hub;
      ports = {
        node = 9100;
        nvidia = 9835;
        zfs = 9134;
        ipmi = 9290;
      };
      serversWith = exporter: lib.filterAttrs (_: s: lib.elem exporter s.exporters) cfg.servers;

      nodeDashboards = pkgs.fetchFromGitHub {
        owner = "rfrail3";
        repo = "grafana-dashboards";
        rev = "fb8ab3ec1444622f76ffc64162e193623e082062";
        hash = "sha256-33Fy5f3DhWqMQQzpHkdezLUrXiWku/HLH/DmuuZ293c=";
      };
      nvidiaDashboards = pkgs.fetchFromGitHub {
        owner = "utkuozdemir";
        repo = "nvidia_gpu_exporter";
        rev = "ca6b809235a8b4ed8e92380733104c90be9e8240";
        hash = "sha256-Yh0iTQjV1oSwVmCIAdt7svG9MrKEewEIBBAPqUzsD88=";
      };
    in
    {
      options.neusis.metrics.hub.servers = lib.mkOption {
        default = { };
        example = {
          server1 = {
            address = "server1";
            exporters = [
              "node"
              "zfs"
            ];
          };
        };
        description = ''
          The machines running `neusis.metrics.exporters`, by the name their series carry as
          `machine`.
        '';
        type = lib.types.attrsOf (
          lib.types.submodule (
            { name, ... }:
            {
              options = {
                address = lib.mkOption {
                  type = lib.types.str;
                  default = name;
                  defaultText = "its name";
                  description = "Where it answers, on the tailnet.";
                };
                exporters = lib.mkOption {
                  type = lib.types.listOf (lib.types.enum (lib.attrNames ports));
                  default = [ "node" ];
                  description = "The exporters it runs.";
                };
              };
            }
          )
        );
      };

      config = lib.mkIf (cfg.enable && cfg.servers != { }) {
        services.vmagent.prometheusConfig.scrape_configs = lib.concatMap (
          exporter:
          let
            servers = serversWith exporter;
          in
          lib.optional (servers != { }) {
            job_name = exporter;
            static_configs = lib.mapAttrsToList (machine: s: {
              targets = [ "${s.address}:${toString ports.${exporter}}" ];
              labels = { inherit machine; };
            }) servers;
          }
        ) (lib.attrNames ports);

        services.grafana.provision.dashboards.settings.providers = [
          {
            name = "servers";
            options.path = pkgs.linkFarm "server-dashboards" (
              [
                {
                  name = "node.json";
                  path = "${nodeDashboards}/prometheus/node-exporter-full.json";
                }
              ]
              ++ lib.optional (serversWith "nvidia" != { }) {
                name = "nvidia.json";
                path = "${nvidiaDashboards}/grafana/dashboard.json";
              }
            );
          }
        ];
      };
    };
}
