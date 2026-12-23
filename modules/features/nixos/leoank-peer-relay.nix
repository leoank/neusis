# `rebelfleet.leoank-peer-relay`: a Tailscale peer relay for anklab's leoank tailnet, on a NixOS host with a
# public address (EXP-20261211-kdyfte).
#
# rogue and the LMB sparks reach each other over leoank (sandhi) only through Tailscale's shared
# DERP relay, about 2.5 MB/s: a firewall on their networks drops the unsolicited inbound UDP a
# direct path needs. Each of them does go direct to a host with a public address, so such a
# host can relay UDP between them. The host's own tailscaled may be on another tailnet (ghost001's
# is on runxi), so this runs a second, relay-only tailscaled: userspace networking (no routes,
# no DNS), its state in memory, joined to leoank as `relay-<host>` with anklab's leoank key,
# then `tailscale set --relay-server-port`. leoank's policy grants `tailscale.com/cap/relay`
# between tag:neusis nodes, so its clients may use it.
#
# The machine defines `age.secrets.sandhiLeoankTsAuthKey` (anklab's leoank key, which it holds
# for sandhi already) and opens the port in its cloud firewall (`neusis.oci.network.<n>.udpPorts`).
# Its own CLI: `tailscale --socket=/run/tailscale-relay-leoank/tailscaled.sock status`.
{ ... }:
{
  flake.neusis.modules.nixos.leoank-peer-relay =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      port = 40000;
      sock = "/run/tailscale-relay-leoank/tailscaled.sock";
      ts = "${pkgs.tailscale}/bin/tailscale --socket=${sock}";
    in
    {
      options.rebelfleet.leoank-peer-relay.enable = lib.mkEnableOption "a peer relay on anklab's leoank tailnet";

      config = lib.mkIf config.rebelfleet.leoank-peer-relay.enable {
        networking.firewall.allowedUDPPorts = [ port ];

        systemd.services.tailscale-relay-leoank = {
          description = "Tailscale peer relay on anklab's leoank tailnet";
          wantedBy = [ "multi-user.target" ];
          wants = [ "network-online.target" ];
          after = [ "network-online.target" ];
          # the daemon's socket appears once it listens; then join and serve relays
          postStart = ''
            for _ in $(seq 60); do [ -S ${sock} ] && break; sleep 0.5; done
            ${ts} up --auth-key=file:${config.age.secrets.sandhiLeoankTsAuthKey.path} --hostname=relay-${config.networking.hostName} --accept-dns=false
            ${ts} set --relay-server-port=${toString port}
          '';
          serviceConfig = {
            ExecStart = lib.concatStringsSep " " [
              "${pkgs.tailscale}/bin/tailscaled"
              "--tun=userspace-networking"
              "--state=mem:"
              "--statedir=/var/lib/tailscale-relay-leoank"
              "--socket=${sock}"
              # its own WireGuard port, any; the relay listens on `port`
              "--port=0"
            ];
            StateDirectory = "tailscale-relay-leoank";
            RuntimeDirectory = "tailscale-relay-leoank";
            Restart = "on-failure";
            RestartSec = 10;
          };
        };
      };
    };
}
