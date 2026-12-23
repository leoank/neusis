# Tests for flake.terranixModules.cloudflare-records: a DNS-only record in the right zone whose
# content is a sensitive variable (never repo content), and an assertion for a hostname outside
# every declared zone.
{ self, inputs, ... }:
{
  tests =
    { pkgs, ... }:
    let
      eval =
        records:
        (inputs.terranix.lib.evalTerranixConfiguration {
          inherit pkgs;
          modules = [
            self.terranixModules.cloudflare-provider
            self.terranixModules.cloudflare-records
            {
              neusis.cloudflare.zones = [
                "example.org"
                "lab.example.org"
              ];
              neusis.cloudflare.records = records;
            }
          ];
        }).config;

      cfg = eval {
        relay = {
          hostname = "relay.lab.example.org";
          variable = "box_public_ip";
        };
      };
      outside = eval {
        stray = {
          hostname = "relay.example.net";
          variable = "x";
        };
      };
    in
    {
      test-a-dns-only-record-from-a-sensitive-variable = {
        expr = {
          record = cfg.resource.cloudflare_dns_record.record_relay;
          variable = cfg.variable.box_public_ip;
        };
        expected = {
          record = {
            zone_id = "\${data.cloudflare_zones.lab_example_org.result[0].id}";
            name = "relay.lab.example.org";
            type = "A";
            content = "\${var.box_public_ip}";
            proxied = false;
            ttl = 300;
            comment = "neusis: record relay";
          };
          variable = {
            type = "string";
            sensitive = true;
          };
        };
      };
      # terranix checks `assertions` while rendering, so this throws.
      test-a-record-outside-the-zones-is-refused = {
        expr = outside.resource;
        expectedError = {
          type = "ThrownError";
          msg = "relay.example.net is under none of the declared zones";
        };
      };
    };
}
