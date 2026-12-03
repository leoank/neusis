# Tests for flake.neusis.features.nixos.metrics-hub (and -grafana-cloud): vmagent scrapes the
# nodes with a `machine` label each into VictoriaMetrics; Grafana reads it as the
# `victoriametrics` datasource with anvesana's dashboards, on the tailnet only; the Grafana
# Cloud feature makes Cloud the first remote write, with the keep-list, and VictoriaMetrics the
# second. agenix is stubbed.
{ self, inputs, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      stubAgenix =
        { lib, ... }:
        {
          options.age.secrets = lib.mkOption {
            default = { };
            type = lib.types.attrsOf (
              lib.types.submodule (
                { name, ... }:
                {
                  options = {
                    rekeyFile = lib.mkOption { type = lib.types.path; };
                    owner = lib.mkOption {
                      type = lib.types.str;
                      default = "root";
                    };
                    # agenix-rekey's: the hub's random secrets name a generator
                    generator = lib.mkOption {
                      type = lib.types.attrsOf lib.types.anything;
                      default = { };
                    };
                    path = lib.mkOption {
                      type = lib.types.str;
                      default = "/run/agenix/${name}";
                    };
                  };
                }
              )
            );
          };
        };
      hub = t.evalNixos {
        system = "aarch64-linux";
        modules = [
          stubAgenix
          self.neusis.features.nixos.metrics-hub
        ];
      };
      cloud = t.evalNixos {
        system = "aarch64-linux";
        modules = [
          stubAgenix
          self.neusis.features.nixos.metrics-hub
          self.neusis.features.nixos.metrics-hub-grafana-cloud
        ];
      };
      job = builtins.head hub.services.vmagent.prometheusConfig.scrape_configs;
      bench = builtins.elemAt hub.services.vmagent.prometheusConfig.scrape_configs 1;
      ds = builtins.head hub.services.grafana.provision.datasources.settings.datasources;
    in
    {
      tests.feature-nixos-metrics-hub = {
        test-scrapes-nodes-into-victoriametrics = {
          expr = {
            vm = hub.services.victoriametrics.listenAddress;
            write = hub.services.vmagent.remoteWrite.url;
            job = job.job_name;
            targets = map (s: "${s.labels.machine}=${builtins.head s.targets}") job.static_configs;
            benchJob = bench.job_name;
            benchTargets = map (s: "${s.labels.machine}=${builtins.head s.targets}") bench.static_configs;
            # a down target logged at most hourly, on the hub and with the Cloud forward
            quietErrors = map (c: lib.elem "-promscrape.suppressScrapeErrorsDelay=1h" c.services.vmagent.extraArgs) [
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
            generated = map (n: hub.age.secrets.${n}.generator.script or null) [
              "grafanaAdminPassword"
              "grafanaSecretKey"
            ];
            secretKey = hub.services.grafana.settings.security.secret_key;
          };
          expected = {
            uid = "victoriametrics";
            url = "http://127.0.0.1:8428";
            dashboards = true;
            tailnet = [ 3000 ];
            public = false;
            password = "$__file{/run/agenix/grafanaAdminPassword}";
            generated = [
              "alnum"
              "alnum"
            ];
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
            first = "https://prometheus-prod-56-prod-us-east-2.grafana.net/api/prom/push";
            auth = "/run/agenix/grafanaCloudPrometheusToken";
            second = true;
            relabel = true;
          };
        };
      };
    };
}
