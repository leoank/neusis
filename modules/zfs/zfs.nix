# ZFS pools of a server: which to import, scrubbing and trimming them, and snapshots.
#
# A pool is imported by name, and not by force: one that another machine had last stays alone
# until someone looks (`zfs_force=1` on the kernel's command line imports it once). With `guid`
# the pool has to be the very one, so a disk from elsewhere with a pool of the same name does not
# take its place. ZFS wants `networking.hostId`, one per machine, to tell machines apart.
#
# The snapshots are of the datasets whose property `com.sun:auto-snapshot` is `true`.
{ ... }:
{
  flake.nixosModules.zfs =
    { config, lib, ... }:
    let
      cfg = config.neusis.zfs;
      keep = cfg.autoSnapshot.keep;
      periods = [
        "frequent"
        "hourly"
        "daily"
        "weekly"
        "monthly"
      ];
      zpool = lib.getExe' config.boot.zfs.package "zpool";
      # there while a pool was imported before its unit started
      there = name: lib.escapeShellArg "/run/neusis-zpool-${name}-was-there";
    in
    {
      options.neusis.zfs = {
        enable = lib.mkEnableOption "ZFS, with its pools imported at boot, scrubbed and trimmed";

        pools = lib.mkOption {
          default = { };
          example = {
            tank.guid = "1234567890123456789";
          };
          description = "The pools to import at boot, by name.";
          type = lib.types.attrsOf (
            lib.types.submodule {
              options.guid = lib.mkOption {
                type = lib.types.nullOr lib.types.str;
                default = null;
                description = ''
                  The pool's id (`zpool get guid <pool>`). A pool with another id that was imported
                  for this name is exported again, and the boot goes on without it. One that was
                  there already stays, whoever uses it, and the switch says that the id is wrong.
                '';
              };
            }
          );
        };

        forceImport = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Import pools another machine had last. It can take a pool from a machine that is
            still using it, which destroys it.
          '';
        };

        autoSnapshot = {
          enable = lib.mkEnableOption "automatic snapshots";
          keep = lib.genAttrs periods (
            period:
            lib.mkOption {
              type = lib.types.ints.unsigned;
              default = 0;
              description = "How many ${period} snapshots to keep; none are made at 0.";
            }
          );
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = cfg.autoSnapshot.enable -> lib.any (p: keep.${p} > 0) periods;
            message = "neusis.zfs.autoSnapshot: on, but `keep` keeps nothing";
          }
        ];

        boot.supportedFilesystems.zfs = true;
        boot.zfs = {
          forceImportRoot = cfg.forceImport;
          forceImportAll = cfg.forceImport;
          extraPools = lib.attrNames cfg.pools;
        };
        services.zfs = {
          autoScrub.enable = true;
          trim.enable = true;
          autoSnapshot = lib.mkIf cfg.autoSnapshot.enable ({ enable = true; } // keep);
        };

        systemd.services = lib.mapAttrs' (
          name: pool:
          lib.nameValuePair "zfs-import-${name}" (
            lib.mkIf (pool.guid != null) {
              preStart = ''
                rm -f ${there name}
                if ${zpool} list -H ${lib.escapeShellArg name} >/dev/null 2>&1; then touch ${there name}; fi
              '';
              postStart = ''
                guid=$(${zpool} get -H -o value guid ${lib.escapeShellArg name})
                if [ "$guid" != ${lib.escapeShellArg pool.guid} ]; then
                  if [ -e ${there name} ]; then
                    echo "the pool ${name} in use is $guid, not ${pool.guid}: left as it is" >&2
                  else
                    echo "the pool ${name} here is $guid, not ${pool.guid}: exporting it" >&2
                    ${zpool} export ${lib.escapeShellArg name}
                  fi
                  exit 1
                fi
              '';
            }
          )
        ) cfg.pools;

        # nixpkgs runs all five timers and has the ones at 0 snapshot nothing
        systemd.timers = lib.mkIf cfg.autoSnapshot.enable (
          lib.listToAttrs (
            map (p: lib.nameValuePair "zfs-snapshot-${p}" { enable = false; }) (
              lib.filter (p: keep.${p} == 0) periods
            )
          )
        );
      };
    };
}
