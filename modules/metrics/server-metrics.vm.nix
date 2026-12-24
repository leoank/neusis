# T3: a server's metrics and journal on the hub. The hub scrapes the server's exporter with its
# `machine` label into VictoriaMetrics, a line of the server's journal comes out of the hub's Loki,
# and Grafana has the datasources and the dashboard. There is no tailnet here, so the ports the
# modules open on it are opened on the test's network.
{ self, ... }:
{
  perSystem =
    {
      pkgs,
      lib,
      vmTest,
      ...
    }:
    {
      checks = lib.optionalAttrs pkgs.stdenv.hostPlatform.isLinux {
        vm-server-metrics = vmTest {
          name = "vm-server-metrics";

          nodes.hub = {
            imports = [ self.nixosModules.metrics ];
            networking.firewall.interfaces.eth1.allowedTCPPorts = [ 3100 ];
            virtualisation.memorySize = 2048;
            neusis.metrics.hub = {
              enable = true;
              adminPasswordFile = "${pkgs.writeText "password" "test-only"}";
              secretKeyFile = "${pkgs.writeText "key" "test-only"}";
              servers.server = { };
              logs.enable = true;
            };
          };

          nodes.server = {
            imports = [ self.nixosModules.metrics ];
            networking.firewall.interfaces.eth1.allowedTCPPorts = [ 9100 ];
            neusis.metrics = {
              exporters.enable = true;
              journal = {
                enable = true;
                hub = "http://hub:3100";
              };
            };
          };

          testScript = ''
            import json

            start_all()
            hub.wait_for_unit("victoriametrics.service")
            hub.wait_for_open_port(3100)
            hub.wait_for_open_port(3000)
            server.wait_for_unit("alloy.service")

            with subtest("the hub has the server's metrics, by its name"):
                query = "curl -sf --data-urlencode 'query=node_memory_MemTotal_bytes{job=\"node\",machine=\"server\"}' http://127.0.0.1:8428/api/v1/query"
                hub.wait_until_succeeds(f"{query} | grep -q '\"machine\":\"server\"'", timeout=120)

            with subtest("a line of the server's journal is in the hub's Loki"):
                server.succeed("systemd-run --unit=marked --wait echo a-line-to-find")
                query = "curl -sf --data-urlencode 'query={machine=\"server\",unit=\"marked.service\"} |= \"a-line-to-find\"' http://127.0.0.1:3110/loki/api/v1/query_range"
                hub.wait_until_succeeds(f"{query} | grep -q a-line-to-find", timeout=120)

            with subtest("from the tailnet lines are only added, not read and not deleted"):
                server.succeed("curl -s http://hub:3100/ >/dev/null")
                for path in ["query_range?query=%7Bmachine%3D%22server%22%7D", "labels", "delete", "push"]:
                    code = server.succeed(f"curl -s -o /dev/null -w '%{{http_code}}' 'http://hub:3100/loki/api/v1/{path}'")
                    assert code == "403", f"{path}: {code}"
                server.fail("curl -s --max-time 3 http://hub:3110/ready")

            with subtest("Grafana shows both"):
                api = "curl -sf -u admin:test-only http://127.0.0.1:3000/api"
                sources = json.loads(hub.succeed(f"{api}/datasources"))
                assert {s["uid"] for s in sources} == {"victoriametrics", "loki"}, sources
                boards = hub.wait_until_succeeds(f"{api}/search?type=dash-db | grep -i 'node exporter'")
                assert "Node Exporter" in boards, boards
          '';
        };
      };
    };
}
