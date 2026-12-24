# Directories shared between servers over NFS 4, on a link of their own.
#
# NFS here trusts the client machine: it takes its word for who a user is, so an export names each
# client by address, and the port is open only on `interfaces`. Where the two machines number their
# users differently, `squashTo` makes everything a client writes belong to one user and group.
{ ... }:
{
  flake.nixosModules.nfs =
    { config, lib, ... }:
    let
      cfg = config.neusis.nfs;
      exported = cfg.exports != { };

      client =
        address: c:
        let
          options = [
            (if c.readOnly then "ro" else "rw")
            "sync"
            "no_subtree_check"
          ]
          ++ lib.optionals (c.squashTo != null) [
            "all_squash"
            "anonuid=${toString c.squashTo.uid}"
            "anongid=${toString c.squashTo.gid}"
          ];
        in
        "${address}(${lib.concatStringsSep "," options})";
    in
    {
      options.neusis.nfs = {
        enable = lib.mkEnableOption "directories shared with other servers over NFS 4";

        exports = lib.mkOption {
          default = { };
          example = {
            "/work/datasets"."192.0.2.2" = {
              squashTo = {
                uid = 65534;
                gid = 2000;
              };
            };
          };
          description = "Directories this machine shares, each with its clients by address.";
          type = lib.types.attrsOf (
            lib.types.attrsOf (
              lib.types.submodule {
                options = {
                  readOnly = lib.mkEnableOption "reading only";
                  squashTo = lib.mkOption {
                    default = null;
                    description = "The user and group that every access from this client counts as.";
                    type = lib.types.nullOr (
                      lib.types.submodule {
                        options = {
                          uid = lib.mkOption {
                            type = lib.types.ints.unsigned;
                            description = "The user's id here.";
                          };
                          gid = lib.mkOption {
                            type = lib.types.ints.unsigned;
                            description = "The group's id here.";
                          };
                        };
                      }
                    );
                  };
                };
              }
            )
          );
        };

        interfaces = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "ibp1s0" ];
          description = "The interfaces the clients come in on. The firewall lets NFS in on no other.";
        };

        mounts = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
          example = {
            "/work/other/datasets" = "192.0.2.1:/work/datasets";
          };
          description = ''
            Directories of other machines, by where they are mounted here: on first use, and dropped
            after ten idle minutes, so that a server that is down holds up neither the boot nor
            anyone who does not use it.
          '';
        };

        idmapDomain = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "example.org";
          description = ''
            Show and set the owners of files by name rather than number, in this domain, the same on
            both sides. Who may read a file still goes by number: where the two machines number their
            users differently, export with `squashTo`, or people get each other's files.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = exported -> cfg.interfaces != [ ];
            message = "neusis.nfs: there are `exports`, but no `interfaces` to reach them on";
          }
        ];

        services.nfs.server = lib.mkIf exported {
          enable = true;
          exports = lib.concatStrings (
            lib.mapAttrsToList (
              path: clients: "${path} ${lib.concatStringsSep " " (lib.mapAttrsToList client clients)}\n"
            ) cfg.exports
          );
        };
        # version 4 alone needs one port open; rpcbind and mountd run, but nobody reaches them
        services.nfs.settings.nfsd = lib.mkIf exported {
          vers3 = false;
          vers4 = true;
        };
        networking.firewall.interfaces = lib.mkIf exported (
          lib.genAttrs cfg.interfaces (_: {
            allowedTCPPorts = [ 2049 ];
          })
        );

        services.nfs.idmapd.settings.General = lib.mkIf (cfg.idmapDomain != null) {
          Domain = cfg.idmapDomain;
        };
        # the kernel sends numbers unless told otherwise
        boot.extraModprobeConfig = lib.mkIf (cfg.idmapDomain != null) ''
          options nfsd nfs4_disable_idmapping=0
          options nfs nfs4_disable_idmapping=0
        '';

        boot.supportedFilesystems.nfs = lib.mkIf (cfg.mounts != { }) true;
        fileSystems = lib.mapAttrs (_: device: {
          inherit device;
          fsType = "nfs";
          # `hard`, the default, on purpose: with `soft` a write can be lost without an error
          options = [
            "nfsvers=4.2"
            "noauto"
            "nofail"
            "_netdev"
            # who may leave a program or a device there is someone else on this machine
            "nosuid"
            "nodev"
            "x-systemd.automount"
            "x-systemd.idle-timeout=10min"
            "x-systemd.mount-timeout=30s"
          ];
        }) cfg.mounts;
      };
    };
}
