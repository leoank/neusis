# Tests for ZFS on a server: pools by name, never by force unless asked, and only the snapshots that
# are kept. That a pool with another id is turned away is server.vm.nix's.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      eval =
        zfs:
        t.eval.nixos {
          modules = [
            self.nixosModules.zfs
            {
              networking.hostId = "deadbeef";
              neusis.zfs = {
                enable = true;
              }
              // zfs;
            }
          ];
        };
      cfg = eval {
        pools = {
          work.guid = "123";
          plain = { };
        };
        autoSnapshot = {
          enable = true;
          keep.daily = 1;
          keep.monthly = 2;
        };
      };
    in
    {
      test-imports-the-named-pools-without-force = {
        expr = {
          pools = cfg.boot.zfs.extraPools;
          force = cfg.boot.zfs.forceImportAll || cfg.boot.zfs.forceImportRoot;
          asked = (eval { forceImport = true; }).boot.zfs.forceImportAll;
          checked = lib.mapAttrs (_: lib.hasInfix "!= 123") {
            work = cfg.systemd.services.zfs-import-work.postStart;
            plain = cfg.systemd.services.zfs-import-plain.postStart;
          };
        };
        expected = {
          pools = [
            "plain"
            "work"
          ];
          force = false;
          asked = true;
          checked = {
            work = true;
            plain = false;
          };
        };
      };

      test-only-the-snapshots-that-are-kept-are-made = {
        expr = {
          kept = {
            inherit (cfg.services.zfs.autoSnapshot) hourly daily monthly;
          };
          timers = lib.filter (p: cfg.systemd.timers."zfs-snapshot-${p}".enable) [
            "frequent"
            "hourly"
            "daily"
            "weekly"
            "monthly"
          ];
        };
        expected = {
          kept = {
            hourly = 0;
            daily = 1;
            monthly = 2;
          };
          timers = [
            "daily"
            "monthly"
          ];
        };
      };

      test-snapshots-that-keep-nothing-are-an-error = {
        expr = t.failedAssertions (eval {
          autoSnapshot.enable = true;
        });
        expected = [ "neusis.zfs.autoSnapshot: on, but `keep` keeps nothing" ];
      };
    };
}
