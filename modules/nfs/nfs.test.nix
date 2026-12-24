# Tests for NFS between servers. That a client mounts the export is server.vm.nix's.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      eval =
        nfs:
        t.eval.nixos {
          modules = [
            self.nixosModules.nfs
            {
              neusis.nfs = {
                enable = true;
              }
              // nfs;
            }
          ];
        };
      exports."/work/datasets" = {
        "192.0.2.2".squashTo = {
          uid = 65534;
          gid = 2000;
        };
        "192.0.2.3".readOnly = true;
      };
    in
    {
      test-exports-to-its-clients-on-their-interface = {
        expr =
          let
            cfg = eval {
              inherit exports;
              interfaces = [ "ib0" ];
              idmapDomain = "example.org";
            };
          in
          {
            line = cfg.services.nfs.server.exports;
            ports = lib.mapAttrs (_: i: i.allowedTCPPorts) cfg.networking.firewall.interfaces;
            everywhere = cfg.networking.firewall.allowedTCPPorts;
            domain = cfg.services.nfs.idmapd.settings.General.Domain;
            version3 = cfg.services.nfs.settings.nfsd.vers3;
          };
        expected = {
          line = "/work/datasets 192.0.2.2(rw,sync,no_subtree_check,all_squash,anonuid=65534,anongid=2000) 192.0.2.3(ro,sync,no_subtree_check)\n";
          ports.ib0 = [ 2049 ];
          everywhere = [ ];
          domain = "example.org";
          version3 = false;
        };
      };

      test-exports-that-nobody-reaches-are-an-error = {
        expr = t.failedAssertions (eval {
          inherit exports;
        });
        expected = [ "neusis.nfs: there are `exports`, but no `interfaces` to reach them on" ];
      };

      test-a-client-mounts-on-use-and-runs-no-server = {
        expr =
          let
            cfg = eval { mounts."/work/other" = "192.0.2.1:/work/datasets"; };
            fs = cfg.fileSystems."/work/other";
          in
          {
            inherit (fs) device fsType;
            onUse = lib.all (o: lib.elem o fs.options) [
              "noauto"
              "nofail"
              "x-systemd.automount"
            ];
            soft = lib.elem "soft" fs.options;
            server = cfg.services.nfs.server.enable;
          };
        expected = {
          device = "192.0.2.1:/work/datasets";
          fsType = "nfs";
          onUse = true;
          soft = false;
          server = false;
        };
      };
    };
}
