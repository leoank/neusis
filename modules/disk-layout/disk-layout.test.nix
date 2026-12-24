# Tests for the disk layout: what it mounts, the pools it makes, and that they are imported.
{ self, inputs, ... }:
{
  tests =
    { t, lib, ... }:
    let
      eval =
        layout:
        (inputs.nixpkgs.lib.nixosSystem {
          modules = [
            self.nixosModules.disk-layout
            self.nixosModules.zfs
            {
              nixpkgs.hostPlatform = "x86_64-linux";
              system.stateVersion = "26.11";
              networking.hostId = "deadbeef";
              boot.loader.systemd-boot.enable = true;
              neusis.disk-layout = {
                enable = true;
                system.disk = "/dev/disk/by-id/system";
              }
              // layout;
            }
          ];
        }).config;
      cfg = eval {
        pools.work = {
          mode = "raidz2";
          disks = lib.genAttrs [ "d0" "d1" "d2" "d3" ] (d: "/dev/disk/by-id/${d}");
          properties.compression = "zstd";
          datasets.scratch = {
            mountpoint = "/work/scratch";
            sync = "disabled";
          };
        };
      };
      pool = cfg.disko.devices.zpool.work;
    in
    {
      test-lays-out-the-system-and-the-pool = {
        expr = {
          mounts = lib.mapAttrs (_: f: f.fsType) cfg.fileSystems;
          inherit (pool) mode;
          compression = pool.rootFsOptions.compression;
          acltype = pool.rootFsOptions.acltype;
          scratch = pool.datasets.scratch.options.sync;
          disks = lib.mapAttrs (_: d: d.device) cfg.disko.devices.disk;
          imported = cfg.boot.zfs.extraPools;
          failed = t.failedAssertions cfg;
        };
        expected = {
          mounts = {
            "/" = "ext4";
            "/boot" = "vfat";
          };
          mode = "raidz2";
          compression = "zstd";
          acltype = "posixacl";
          scratch = "disabled";
          disks = {
            system = "/dev/disk/by-id/system";
            d0 = "/dev/disk/by-id/d0";
            d1 = "/dev/disk/by-id/d1";
            d2 = "/dev/disk/by-id/d2";
            d3 = "/dev/disk/by-id/d3";
          };
          imported = [ "work" ];
          failed = [ ];
        };
      };

      test-two-disks-of-one-name-are-an-error = {
        expr = t.failedAssertions (eval {
          pools = lib.genAttrs [ "a" "b" ] (p: {
            mode = "stripe";
            disks.d0 = "/dev/disk/by-id/${p}";
          });
        });
        expected = [ "neusis.disk-layout: two disks have one name, and `system` is the system's" ];
      };
    };
}
