# Tests for rebelfleet.leoank-peer-relay: a second, relay-only tailscaled on
# leoank (userspace, state in memory, its own socket), joined with the machine's leoank key and
# serving peer relays on UDP 40000, which the host firewall opens (EXP-20261211-kdyfte).
{ self, ... }:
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
                  options.path = lib.mkOption {
                    type = lib.types.str;
                    default = "/run/agenix/${name}";
                  };
                }
              )
            );
          };
          config.age.secrets.sandhiLeoankTsAuthKey = { };
        };
      cfg = t.evalNixos {
        system = "aarch64-linux";
        modules = [
          stubAgenix
          self.neusis.modules.nixos.leoank-peer-relay
          { rebelfleet.leoank-peer-relay.enable = true; }
          { networking.hostName = "box1"; }
        ];
      };
      svc = cfg.systemd.services.tailscale-relay-leoank;
      up = svc.postStart;
    in
    {
      tests.fleet-leoank-peer-relay = {
        test-relay-only-tailscaled = {
          expr = {
            daemon = lib.all (f: lib.hasInfix f svc.serviceConfig.ExecStart) [
              "--tun=userspace-networking"
              "--state=mem:"
              "--socket=/run/tailscale-relay-leoank/tailscaled.sock"
            ];
            joins = lib.hasInfix "up --auth-key=file:/run/agenix/sandhiLeoankTsAuthKey" up;
            name = lib.hasInfix "--hostname=relay-box1" up;
            relays = lib.hasInfix "set --relay-server-port=40000" up;
            firewall = lib.elem 40000 cfg.networking.firewall.allowedUDPPorts;
            onBoot = svc.wantedBy;
          };
          expected = {
            daemon = true;
            joins = true;
            name = true;
            relays = true;
            firewall = true;
            onBoot = [ "multi-user.target" ];
          };
        };
      };
    };
}
