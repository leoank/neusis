# The journals of the fleet's servers in one place: `neusis.metrics.hub.logs`, a Loki beside the
# hub's VictoriaMetrics, and a datasource for it in the hub's Grafana. The servers send to it
# (`neusis.metrics.journal`).
#
# Loki asks nobody who they are, and a journal is not for everyone with an account on some machine of
# the tailnet. So it listens on loopback, for Grafana, and nginx passes on one thing from the
# tailnet: new lines. Whoever is on it can add some, under any machine's name, but read or delete
# none. Whoever has an account on the hub itself can do both.
{ ... }:
{
  flake.nixosModules.metrics =
    { config, lib, ... }:
    let
      hub = config.neusis.metrics.hub;
      cfg = hub.logs;
      dir = config.services.loki.dataDir;
      port = 3100; # what the servers send to
      loki = "127.0.0.1:${toString lokiPort}";
      lokiPort = 3110;
    in
    {
      options.neusis.metrics.hub.logs = {
        enable = lib.mkEnableOption "a Loki on the hub for the servers' journals";
        retention = lib.mkOption {
          type = lib.types.str;
          default = "90d";
          description = "How long a line is kept.";
        };
      };

      config = lib.mkIf (hub.enable && cfg.enable) {
        assertions = [
          {
            assertion = config.networking.firewall.enable;
            message = "neusis.metrics.hub.logs: without the firewall every network can add lines, not only the tailnet";
          }
        ];

        services.loki = {
          enable = true;
          configuration = {
            auth_enabled = false;
            analytics.reporting_enabled = false;
            server = {
              http_listen_address = "127.0.0.1";
              http_listen_port = lokiPort;
              # its own parts talk to each other over grpc
              grpc_listen_address = "127.0.0.1";
            };
            common = {
              path_prefix = dir;
              replication_factor = 1;
              instance_addr = "127.0.0.1";
              ring.kvstore.store = "inmemory";
              storage.filesystem = {
                chunks_directory = "${dir}/chunks";
                rules_directory = "${dir}/rules";
              };
            };
            schema_config.configs = [
              {
                # the day before anything could have been stored; a later change of schema is a
                # second entry, never an edit of this one
                from = "2026-12-01";
                store = "tsdb";
                object_store = "filesystem";
                schema = "v13";
                index = {
                  prefix = "index_";
                  period = "24h";
                };
              }
            ];
            limits_config.retention_period = cfg.retention;
            compactor = {
              working_directory = "${dir}/compactor";
              retention_enabled = true;
              delete_request_store = "filesystem";
            };
          };
        };
        services.nginx = {
          enable = true;
          virtualHosts.neusis-logs = {
            listen = [
              {
                addr = "0.0.0.0";
                inherit port;
              }
            ];
            locations."/".return = "403";
            locations."= /loki/api/v1/push" = {
              # the path in full, so that Loki sees this one however the client wrote it
              proxyPass = "http://${loki}/loki/api/v1/push";
              extraConfig = ''
                limit_except POST { deny all; }
                client_max_body_size 16m;
              '';
            };
          };
        };
        networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ port ];

        services.grafana.provision.datasources.settings.datasources = [
          {
            name = "Loki";
            uid = "loki";
            type = "loki";
            url = "http://${loki}";
          }
        ];
      };
    };
}
