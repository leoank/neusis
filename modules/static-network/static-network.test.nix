# Tests for fixed addresses: a bond over its ports, a direct link, and NetworkManager off both.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      cfg = t.eval.nixos {
        modules = [
          self.nixosModules.static-network
          {
            neusis.static-network = {
              enable = true;
              bonds.bond0 = {
                macs = [
                  "02:00:00:00:00:01"
                  "02:00:00:00:00:02"
                ];
                address = "192.0.2.10/24";
                gateway = "192.0.2.1";
                dns = [ "192.0.2.53" ];
              };
              links.ib0.address = "198.51.100.1/24";
              infinibandGuids = [ "0x1" ];
            };
          }
        ];
      };
      networks = cfg.systemd.network.networks;
    in
    {
      test-a-bond-over-its-ports = {
        expr = {
          mode = cfg.systemd.network.netdevs."10-bond0".bondConfig.Mode;
          ports = lib.concatMap (
            n: lib.optional (n.networkConfig.Bond or null == "bond0") n.matchConfig.PermanentMACAddress
          ) (lib.attrValues networks);
          inherit (networks."40-bond0".networkConfig) Address Gateway DNS;
          online = networks."40-bond0".linkConfig.RequiredForOnline;
        };
        expected = {
          mode = "802.3ad";
          ports = [
            "02:00:00:00:00:01"
            "02:00:00:00:00:02"
          ];
          Address = "192.0.2.10/24";
          Gateway = "192.0.2.1";
          DNS = [ "192.0.2.53" ];
          online = "routable";
        };
      };

      # the other end being off must not hold up the boot
      test-a-direct-link-is-not-waited-for = {
        expr = {
          address = networks."50-ib0".networkConfig.Address;
          online = networks."50-ib0".linkConfig.RequiredForOnline;
          infiniband = cfg.hardware.infiniband.enable;
          unmanaged = cfg.networking.networkmanager.unmanaged;
        };
        expected = {
          address = "198.51.100.1/24";
          online = "no";
          infiniband = true;
          unmanaged = [
            "interface-name:bond0"
            "interface-name:ib0"
            "mac:02:00:00:00:00:01"
            "mac:02:00:00:00:00:02"
          ];
        };
      };
    };
}
