# Tests for the `cloudflare-leoank` stack (fleet/infra/cloudflare-leoank.nix):
# the leoank.me zone, ghost001's tunnel bound to its machine, the token
# output the host secret is filled from, and the validate check.
{ self, ... }:
{
  tests =
    {
      t,
      config,
      system,
      ...
    }:
    let
      stack = config.terranix.terranixConfigurations.cloudflare-leoank;
      tf = stack.result.terraformConfiguration.config;
    in
    {
      test-ghost001-tunnel-under-leoank-me = {
        expr = {
          workdir = stack.workdir;
          zones = builtins.attrNames tf.data.cloudflare_zones;
          tunnel =
            tf.resource.cloudflare_zero_trust_tunnel_cloudflared.ghost001.name
            == self.neusis.machines.ghost001.name;
          catchAll =
            (builtins.head (
              builtins.filter (
                r: !(r ? hostname)
              ) tf.resource.cloudflare_zero_trust_tunnel_cloudflared_config.ghost001.config.ingress
            )).service;
          # public hostnames routed to ghost001, before the catch-all
          routes = map (r: "${r.hostname}=${r.service}") (
            builtins.filter (
              r: r ? hostname
            ) tf.resource.cloudflare_zero_trust_tunnel_cloudflared_config.ghost001.config.ingress
          );
          tokenOutput = tf.output ? tunnel_token_ghost001;
          # sandhi's iroh relay, DNS-only to ghost001's address from tf.env (not the repo)
          relayRecord = {
            inherit (tf.resource.cloudflare_dns_record.record_sandhi_iroh)
              name
              type
              content
              proxied
              ;
            secret = tf.variable.ghost001_public_ip.sensitive;
          };
          encrypted = tf.terraform.encryption.state.enforced;
          check = self.checks.${system} ? tofu-validate-cloudflare-leoank;
        };
        expected = {
          workdir = "infra/cloudflare-leoank";
          zones = [ "leoank_me" ];
          tunnel = true;
          catchAll = "http_status:404";
          routes = [ "lean.leoank.me=http://localhost:8123" ];
          tokenOutput = true;
          relayRecord = {
            name = "sandhi-iroh.leoank.me";
            type = "A";
            content = "\${var.ghost001_public_ip}";
            proxied = false;
            secret = true;
          };
          encrypted = true;
          check = true;
        };
      };
    };
}
