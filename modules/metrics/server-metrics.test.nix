# Tests for a server's metrics and journal: which exporters run, that nothing answers outside the
# tailnet, and the hub's side of both. That they arrive is server-metrics.vm.nix's.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      server =
        extra:
        t.eval.nixos {
          modules = [
            self.nixosModules.default
            {
              networking.hostName = "server1";
              networking.hostId = "deadbeef";
              neusis.metrics.exporters.enable = true;
              neusis.metrics.journal = {
                enable = true;
                hub = "http://hub:3100";
              };
            }
            extra
          ];
        };
      hub =
        extra:
        t.eval.nixos {
          modules = [
            self.nixosModules.metrics
            {
              neusis.metrics.hub = {
                enable = true;
                adminPasswordFile = "/run/agenix/a";
                secretKeyFile = "/run/agenix/b";
              };
            }
            extra
          ];
        };
      full = hub {
        neusis.metrics.hub = {
          servers = {
            server1.exporters = [
              "node"
              "zfs"
            ];
            server2.address = "elsewhere";
          };
          logs.enable = true;
        };
      };
      jobs = cfg: map (j: j.job_name) cfg.services.vmagent.prometheusConfig.scrape_configs;
      job = lib.findFirst (
        j: j.job_name == "node"
      ) null full.services.vmagent.prometheusConfig.scrape_configs;
      uids =
        cfg:
        lib.naturalSort (map (d: d.uid) cfg.services.grafana.provision.datasources.settings.datasources);
    in
    {
      test-exporters-follow-the-machines-capabilities = {
        expr = map (extra: (server extra).networking.firewall.interfaces.tailscale0.allowedTCPPorts) [
          { }
          {
            neusis.zfs.enable = true;
            neusis.ipmi.enable = true;
          }
          { neusis.metrics.exporters.node.enable = false; }
        ];
        expected = [
          [ 9100 ]
          [
            9100
            9134
            9290
          ]
          [ ]
        ];
      };

      test-without-a-firewall-they-are-an-error = {
        expr = t.failedAssertions (server {
          networking.firewall.enable = false;
        });
        expected = [
          "neusis.metrics.exporters: without the firewall they answer every network, not only the tailnet"
        ];
      };

      test-the-journal-goes-to-the-hub-under-the-machines-name = {
        expr =
          let
            text = (server { }).environment.etc."alloy/config.alloy".text;
          in
          map (s: lib.hasInfix s text) [
            ''machine = "server1"''
            ''url = "http://hub:3100/loki/api/v1/push"''
          ];
        expected = [
          true
          true
        ];
      };

      test-the-hub-scrapes-each-by-its-name = {
        expr = {
          jobs = jobs full;
          targets = map (s: "${s.labels.machine}=${lib.head s.targets}") job.static_configs;
        };
        expected = {
          jobs = [
            "node"
            "zfs"
            "anvesana"
            "anvesana-bench"
          ];
          targets = [
            "server1=server1:9100"
            "server2=elsewhere:9100"
          ];
        };
      };

      test-logs-are-kept-on-the-hub-for-the-tailnet = {
        expr = {
          uids = uids full;
          retention = full.services.loki.configuration.limits_config.retention_period;
          deletes = full.services.loki.configuration.compactor.retention_enabled;
          tailnet = lib.sort lib.lessThan full.networking.firewall.interfaces.tailscale0.allowedTCPPorts;
          everywhere = full.networking.firewall.allowedTCPPorts;
        };
        expected = {
          uids = [
            "loki"
            "victoriametrics"
          ];
          retention = "90d";
          deletes = true;
          tailnet = [
            3000
            3100
          ];
          everywhere = [ ];
        };
      };

      test-a-hub-without-servers-is-as-before = {
        expr = {
          jobs = jobs (hub { });
          uids = uids (hub { });
          loki = (hub { }).services.loki.enable;
        };
        expected = {
          jobs = [
            "anvesana"
            "anvesana-bench"
          ];
          uids = [ "victoriametrics" ];
          loki = false;
        };
      };
    };
}
