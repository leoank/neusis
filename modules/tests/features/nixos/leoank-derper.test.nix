# Tests for flake.neusis.features.nixos.leoank-derper: derper on TCP 443 with STUN on 3478,
# a self-signed certificate for `derp-<host>`, and clients verified by the leoank relay's own
# tailscaled (EXP-20261214-ed8pcx).
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      cfg = t.evalNixos {
        system = "aarch64-linux";
        modules = [
          self.neusis.features.nixos.leoank-derper
          { networking.hostName = "box1"; }
        ];
      };
      svc = cfg.systemd.services.leoank-derper;
      exec = svc.serviceConfig.ExecStart;
    in
    {
      tests.feature-nixos-leoank-derper = {
        test-derper-on-443-verified-by-leoank = {
          expr = {
            flags = lib.all (f: lib.hasInfix f exec) [
              "-a :443"
              "-http-port -1"
              "-stun-port 3478"
              "-hostname derp-box1"
              "-certmode manual"
              "-verify-clients"
              "-socket /run/tailscale-relay-leoank/tailscaled.sock"
            ];
            cert = lib.hasInfix "-subj /CN=derp-box1" svc.preStart;
            pin = lib.hasInfix "derpMap CertName: sha256-raw:" svc.preStart;
            after = lib.elem "tailscale-relay-leoank.service" svc.after;
            tcp = lib.elem 443 cfg.networking.firewall.allowedTCPPorts;
            udp = lib.elem 3478 cfg.networking.firewall.allowedUDPPorts;
            caps = svc.serviceConfig.AmbientCapabilities;
          };
          expected = {
            flags = true;
            cert = true;
            pin = true;
            after = true;
            tcp = true;
            udp = true;
            caps = [ "CAP_NET_BIND_SERVICE" ];
          };
        };
      };
    };
}
