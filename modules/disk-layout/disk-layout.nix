# The disks of a server, laid out with disko: one for the system (an EFI partition and ext4), and
# ZFS pools over the rest. It is what an installation makes, and what mounts `/` and `/boot`
# afterwards; disko does not run on a switch, so a pool that grew by hand is written down here for
# the next installation, and a changed property of a dataset is set with `zfs set`.
#
# The datasets are mounted by ZFS itself, at their `mountpoint`, not from fstab.
{ inputs, ... }:
{
  flake-file.inputs.disko = {
    url = "github:nix-community/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.nixosModules.disk-layout =
    { config, lib, ... }:
    let
      cfg = config.neusis.disk-layout;
      disk = lib.types.strMatching "/dev/.+";
      properties = lib.types.attrsOf lib.types.str;
    in
    {
      imports = [ inputs.disko.nixosModules.disko ];

      options.neusis.disk-layout = {
        enable = lib.mkEnableOption "a disko layout of one system disk and ZFS pools";

        system = {
          disk = lib.mkOption {
            type = disk;
            example = "/dev/disk/by-id/nvme-Example_SSD_4TB_SERIAL";
            description = "The disk the system is on. By id: the other names change between boots.";
          };
          bootSize = lib.mkOption {
            type = lib.types.str;
            default = "1G";
            description = "Size of the EFI partition, which holds the kernels.";
          };
        };

        pools = lib.mkOption {
          default = { };
          description = "ZFS pools, by name. Each is also in `neusis.zfs.pools`.";
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                disks = lib.mkOption {
                  type = lib.types.attrsOf disk;
                  example = {
                    data0 = "/dev/disk/by-id/nvme-Example_15TB_SERIAL0";
                  };
                  description = "Its disks, each by a name for its partition and its id.";
                };
                mode = lib.mkOption {
                  type = lib.types.enum [
                    "stripe"
                    "mirror"
                    "raidz1"
                    "raidz2"
                    "raidz3"
                  ];
                  description = ''
                    How the disks are combined. In a `stripe` of several, one failed disk loses the
                    whole pool; nothing but a new pool changes this later.
                  '';
                };
                properties = lib.mkOption {
                  type = properties;
                  default = { };
                  example = {
                    "com.sun:auto-snapshot" = "true";
                  };
                  description = "Properties of the pool's root, which its datasets inherit.";
                };
                datasets = lib.mkOption {
                  type = lib.types.attrsOf properties;
                  default = { };
                  example = {
                    datasets = {
                      mountpoint = "/work/datasets";
                      recordsize = "1M";
                    };
                  };
                  description = "Its datasets, each by its path in the pool and its properties.";
                };
              };
            }
          );
        };
      };

      config = lib.mkIf cfg.enable {
        neusis.zfs = lib.mkIf (cfg.pools != { }) {
          enable = true;
          pools = lib.mapAttrs (_: _: { }) cfg.pools;
        };

        disko.devices.disk =
          lib.foldl' lib.mergeAttrs
            {
              system = {
                type = "disk";
                device = cfg.system.disk;
                content = {
                  type = "gpt";
                  partitions = {
                    boot = {
                      size = cfg.system.bootSize;
                      type = "EF00";
                      content = {
                        type = "filesystem";
                        format = "vfat";
                        mountpoint = "/boot";
                        mountOptions = [ "umask=0077" ];
                      };
                    };
                    root = {
                      size = "100%";
                      content = {
                        type = "filesystem";
                        format = "ext4";
                        mountpoint = "/";
                      };
                    };
                  };
                };
              };
            }
            (
              lib.mapAttrsToList (
                pool: p:
                lib.mapAttrs (_: device: {
                  type = "disk";
                  inherit device;
                  content = {
                    type = "gpt";
                    partitions.zfs = {
                      size = "100%";
                      content = {
                        type = "zfs";
                        inherit pool;
                      };
                    };
                  };
                }) p.disks
              ) cfg.pools
            );

        disko.devices.zpool = lib.mapAttrs (_: p: {
          type = "zpool";
          mode = if p.mode == "stripe" then "" else p.mode;
          options = {
            ashift = "12"; # 4K sectors
            autotrim = "on";
          };
          rootFsOptions = {
            mountpoint = "none";
            compression = "lz4";
            atime = "off";
            xattr = "sa";
            acltype = "posixacl";
            dnodesize = "auto";
            normalization = "formD";
          }
          // p.properties;
          datasets = lib.mapAttrs (_: options: {
            type = "zfs_fs";
            inherit options;
          }) p.datasets;
        }) cfg.pools;

        assertions = [
          {
            assertion =
              let
                names = [ "system" ] ++ lib.concatMap (p: lib.attrNames p.disks) (lib.attrValues cfg.pools);
              in
              lib.allUnique names;
            message = "neusis.disk-layout: two disks have one name, and `system` is the system's";
          }
        ];
      };
    };
}
