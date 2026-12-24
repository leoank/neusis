# A server's fixed addresses with systemd-networkd: ports bonded into one link, and direct links to
# other servers (InfiniBand, a cable). NetworkManager, where it runs too, keeps off all of them.
{ ... }:
{
  flake.nixosModules.static-network =
    { config, lib, ... }:
    let
      cfg = config.neusis.static-network;
      address = lib.mkOption {
        type = lib.types.strMatching ".+/[0-9]+";
        example = "192.0.2.10/24";
        description = "Its address, with the length of the network's prefix.";
      };
    in
    {
      options.neusis.static-network = {
        enable = lib.mkEnableOption "fixed addresses with systemd-networkd";

        bonds = lib.mkOption {
          default = { };
          description = "Links made of several ethernet ports, by name.";
          type = lib.types.attrsOf (
            lib.types.submodule {
              options = {
                inherit address;
                macs = lib.mkOption {
                  type = lib.types.nonEmptyListOf lib.types.str;
                  description = "The hardware addresses of its ports.";
                };
                mode = lib.mkOption {
                  type = lib.types.str;
                  default = "802.3ad";
                  description = "The bonding mode. `802.3ad` (LACP) needs the switch to know of it.";
                };
                gateway = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "The network's gateway, on the bond that leads out.";
                };
                dns = lib.mkOption {
                  type = lib.types.listOf lib.types.str;
                  default = [ ];
                  description = "Name servers reached through it.";
                };
              };
            }
          );
        };

        links = lib.mkOption {
          default = { };
          example = {
            ibp1s0.address = "192.0.2.1/24";
          };
          description = "Direct links to other machines, by interface.";
          type = lib.types.attrsOf (lib.types.submodule { options = { inherit address; }; });
        };

        infinibandGuids = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          example = [ "0x0002c90300a1b2c3" ];
          description = "The port GUIDs of InfiniBand cards. Any turns InfiniBand on, with a subnet manager for them.";
        };
      };

      config = lib.mkIf cfg.enable {
        networking.useDHCP = lib.mkDefault false;
        networking.networkmanager.unmanaged =
          map (i: "interface-name:${i}") (lib.attrNames cfg.bonds ++ lib.attrNames cfg.links)
          ++ map (m: "mac:${m}") (lib.concatMap (b: b.macs) (lib.attrValues cfg.bonds));

        hardware.infiniband = lib.mkIf (cfg.infinibandGuids != [ ]) {
          enable = true;
          guids = cfg.infinibandGuids;
        };

        systemd.network = {
          enable = true;
          netdevs = lib.mapAttrs' (
            name: b:
            lib.nameValuePair "10-${name}" {
              netdevConfig = {
                Kind = "bond";
                Name = name;
              };
              bondConfig = {
                Mode = b.mode;
                MIIMonitorSec = "100ms";
              }
              // lib.optionalAttrs (b.mode == "802.3ad") {
                TransmitHashPolicy = "layer3+4";
              };
            }
          ) cfg.bonds;

          networks = lib.mkMerge [
            (lib.concatMapAttrs (
              name: b:
              lib.listToAttrs (
                lib.imap0 (
                  i: mac:
                  lib.nameValuePair "30-${name}-${toString i}" {
                    # the bond takes the address of a port, and is not one
                    matchConfig = {
                      PermanentMACAddress = mac;
                      Type = "ether";
                    };
                    networkConfig.Bond = name;
                  }
                ) b.macs
              )
            ) cfg.bonds)
            (lib.mapAttrs' (
              name: b:
              lib.nameValuePair "40-${name}" {
                matchConfig.Name = name;
                networkConfig = {
                  Address = b.address;
                  DHCP = "no";
                  DNS = b.dns;
                }
                // lib.optionalAttrs (b.gateway != null) { Gateway = b.gateway; };
                linkConfig.RequiredForOnline = if b.gateway != null then "routable" else "no";
              }
            ) cfg.bonds)
            (lib.mapAttrs' (
              name: l:
              lib.nameValuePair "50-${name}" {
                matchConfig.Name = name;
                networkConfig = {
                  Address = l.address;
                  DHCP = "no";
                };
                # the machine at the other end may be off
                linkConfig.RequiredForOnline = "no";
              }
            ) cfg.links)
          ];
        };
      };
    };
}
