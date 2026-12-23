# Tests for neusis.metrics.hub (and .grafanaCloud): vmagent scrapes the
# nodes with a `machine` label each into VictoriaMetrics; Grafana reads it as the
# `victoriametrics` datasource with anvesana's dashboards, on the tailnet only; the Grafana
# Cloud option makes Cloud the first remote write, with the keep-list, and VictoriaMetrics the
# second.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      enabled.neusis.metrics.hub = {
        enable = true;
        nodes = {
          ghost001 = "127.0.0.1:9478";
          curiosity = "curiosity:9478";
          rogue = "rogue:9478";
        };
        adminPasswordFile = "/run/agenix/grafanaAdminPassword";
        secretKeyFile = "/run/agenix/grafanaSecretKey";
      };
      hub = t.evalNixos {
        system = "aarch64-linux";
        modules = [
          self.nixosModules.metrics
          enabled
        ];
      };
      cloud = t.evalNixos {
        system = "aarch64-linux";
        modules = [
          self.nixosModules.metrics
          enabled
          {
            neusis.metrics.hub.grafanaCloud = {
              enable = true;
              url = "https://prometheus.example/api/prom/push";
              username = "1";
              tokenFile = "/run/agenix/grafanaCloudPrometheusToken";
            };
          }
        ];
      };
      job = builtins.head hub.services.vmagent.prometheusConfig.scrape_configs;
      bench = builtins.elemAt hub.services.vmagent.prometheusConfig.scrape_configs 1;
      ds = builtins.head hub.services.grafana.provision.datasources.settings.datasources;
    in
    {
      tests.metrics-hub = {
        test-scrapes-nodes-into-victoriametrics = {
          expr = {
            vm = hub.services.victoriametrics.listenAddress;
            write = hub.services.vmagent.remoteWrite.url;
            job = job.job_name;
            targets = map (s: "${s.labels.machine}=${builtins.head s.targets}") job.static_configs;
            benchJob = bench.job_name;
            benchTargets = map (s: "${s.labels.machine}=${builtins.head s.targets}") bench.static_configs;
            # a down target logged at most hourly, on the hub and with the Cloud forward
            quietErrors =
              map (c: lib.elem "-promscrape.suppressScrapeErrorsDelay=1h" c.services.vmagent.extraArgs)
                [
                  hub
                  cloud
                ];
          };
          expected = {
            vm = "127.0.0.1:8428";
            write = "http://127.0.0.1:8428/api/v1/write";
            job = "anvesana";
            targets = [
              "curiosity=curiosity:9478"
              "ghost001=127.0.0.1:9478"
              "rogue=rogue:9478"
            ];
            benchJob = "anvesana-bench";
            benchTargets = [
              "curiosity=curiosity:9479"
              "ghost001=127.0.0.1:9479"
              "rogue=rogue:9479"
            ];
            quietErrors = [
              true
              true
            ];
          };
        };
        test-grafana-on-tailnet-with-dashboards = {
          expr = {
            uid = ds.uid;
            url = ds.url;
            dashboards = lib.hasSuffix "/dashboards" (builtins.head hub.services.grafana.provision.dashboards.settings.providers)
            .options.path;
            tailnet = hub.networking.firewall.interfaces.tailscale0.allowedTCPPorts;
            public = lib.elem 3000 hub.networking.firewall.allowedTCPPorts;
            password = hub.services.grafana.settings.security.admin_password;
            secretKey = hub.services.grafana.settings.security.secret_key;
          };
          expected = {
            uid = "victoriametrics";
            url = "http://127.0.0.1:8428";
            dashboards = true;
            tailnet = [ 3000 ];
            public = false;
            password = "$__file{/run/agenix/grafanaAdminPassword}";
            secretKey = "$__file{/run/agenix/grafanaSecretKey}";
          };
        };
        test-grafana-cloud-first-victoriametrics-second = {
          expr = {
            first = cloud.services.vmagent.remoteWrite.url;
            auth = cloud.services.vmagent.remoteWrite.basicAuthPasswordFile;
            second = lib.elem "-remoteWrite.url=http://127.0.0.1:8428/api/v1/write" cloud.services.vmagent.extraArgs;
            relabel = lib.any (
              a: lib.hasPrefix "-remoteWrite.urlRelabelConfig=" a && lib.hasSuffix "," a
            ) cloud.services.vmagent.extraArgs;
          };
          expected = {
            first = "https://prometheus.example/api/prom/push";
            auth = "/run/agenix/grafanaCloudPrometheusToken";
            second = true;
            relabel = true;
          };
        };
      };
    };
}
