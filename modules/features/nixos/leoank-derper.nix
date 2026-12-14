# Neusis feature: a DERP server of anklab's own for the leoank tailnet, on a NixOS host with a
# public address (EXP-20261214-ed8pcx).
#
# A node whose network blocks UDP (oppy) reaches the others only through DERP over TCP 443, and
# Tailscale's shared regions cap that at about 0.5 MB/s (EXP-20261211-r7c47h). This derper has
# no such cap. It listens on TCP 443 itself (no nginx) with STUN on UDP 3478, and admits only
# leoank's nodes: `-verify-clients` asks the relay-only tailscaled of `leoank-peer-relay`, which
# is on leoank (the host's own one may be on another tailnet, as ghost001's is on runxi).
#
# No DNS name: the certificate is self-signed for the name `derp-<host>` and pinned by hash in
# leoank's derpMap (`"HostName": "derp-<host>"`, the address in `"IPv4"`, `"CertName":
# "sha256-raw:<hash>"`); the unit logs the CertName line at every start.
#
# Needs the `leoank-peer-relay` feature, and the ports open in the cloud firewall
# (`neusis.oci.network.<n>.tcpPorts` / `udpPorts`).
{ ... }:
{
  flake.neusis.features.nixos.leoank-derper =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      name = "derp-${config.networking.hostName}";
      dir = "/var/lib/leoank-derper";
      crt = "${dir}/${name}.crt";
      ssl = "${pkgs.openssl}/bin/openssl";
    in
    {
      networking.firewall.allowedTCPPorts = [ 443 ];
      networking.firewall.allowedUDPPorts = [ 3478 ];

      systemd.services.leoank-derper = {
        description = "DERP server for anklab's leoank tailnet";
        wantedBy = [ "multi-user.target" ];
        wants = [ "tailscale-relay-leoank.service" ];
        after = [
          "network-online.target"
          "tailscale-relay-leoank.service"
        ];
        preStart = ''
          if [ ! -s ${crt} ]; then
            ${ssl} req -x509 -newkey ec -pkeyopt ec_paramgen_curve:prime256v1 -nodes -days 3650 -subj /CN=${name} -addext subjectAltName=DNS:${name} -keyout ${dir}/${name}.key -out ${crt}
          fi
          echo "derpMap CertName: sha256-raw:$(${ssl} x509 -in ${crt} -outform der | sha256sum | cut -d' ' -f1)"
        '';
        serviceConfig = {
          ExecStart = lib.concatStringsSep " " [
            "${pkgs.tailscale.derper}/bin/derper"
            "-a :443"
            "-http-port -1"
            "-stun-port 3478"
            "-hostname ${name}"
            "-certmode manual"
            "-certdir ${dir}"
            "-c ${dir}/derper.key"
            "-verify-clients"
            "-socket /run/tailscale-relay-leoank/tailscaled.sock"
          ];
          DynamicUser = true;
          StateDirectory = "leoank-derper";
          AmbientCapabilities = [ "CAP_NET_BIND_SERVICE" ];
          CapabilityBoundingSet = [ "CAP_NET_BIND_SERVICE" ];
          NoNewPrivileges = true;
          Restart = "always";
          RestartSec = 5;
        };
      };
    };
}
