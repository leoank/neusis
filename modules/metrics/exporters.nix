# Prometheus exporters on a server: `neusis.metrics.exporters`, NixOS. The hub scrapes them
# (`neusis.metrics.hub.servers`), and their ports are open on the tailnet only: they answer anyone.
#
# Besides the machine itself, there is one for each of the capabilities it has: its GPUs, its
# pools, its board's sensors.
{ ... }:
{
  flake.nixosModules.metrics =
    { config, lib, ... }:
    let
      cfg = config.neusis.metrics.exporters;
      exporters = config.services.prometheus.exporters;
      # nixpkgs' name for each
      upstream = {
        node = "node";
        nvidia = "nvidia-gpu";
        zfs = "zfs";
        ipmi = "ipmi";
      };
      running = lib.filterAttrs (name: _: cfg.${name}.enable) upstream;
      each =
        name: what: default:
        lib.mkOption {
          type = lib.types.bool;
          default = default.value;
          defaultText = lib.literalExpression default.text;
          description = "Whether to export ${what}.";
        };
      of = capability: {
        value = config.neusis.${capability}.enable or false;
        text = "config.neusis.${capability}.enable";
      };
    in
    {
      options.neusis.metrics.exporters = {
        enable = lib.mkEnableOption "Prometheus exporters for the hub to scrape";
        node.enable = each "node" "the machine's own metrics" {
          value = true;
          text = "true";
        };
        nvidia.enable = each "nvidia" "the GPUs'" (of "nvidia");
        zfs.enable = each "zfs" "the ZFS pools'" (of "zfs");
        ipmi.enable = each "ipmi" "the board's sensors" (of "ipmi");
      };

      config = lib.mkIf cfg.enable {
        assertions = [
          {
            assertion = config.networking.firewall.enable;
            message = "neusis.metrics.exporters: without the firewall they answer every network, not only the tailnet";
          }
          {
            assertion = cfg.ipmi.enable -> config.users.groups ? ipmiusers;
            message = "neusis.metrics.exporters.ipmi: it reads the board as a member of `ipmiusers`; set `neusis.ipmi.enable`";
          }
        ];

        services.prometheus.exporters = lib.mkMerge [
          (lib.mapAttrs' (_: name: lib.nameValuePair name { enable = true; }) running)
          (lib.mkIf cfg.ipmi.enable {
            # It asks the board through /dev/ipmi0 by itself, as a member of the group it belongs to.
            # FreeIPMI's programs, which it would run, do nothing for who is not root.
            ipmi.extraFlags = [ "--native-ipmi" ];
          })
        ];

        networking.firewall.interfaces.tailscale0.allowedTCPPorts = map (name: exporters.${name}.port) (
          lib.attrValues running
        );

        systemd.services.prometheus-ipmi-exporter = lib.mkIf cfg.ipmi.enable {
          serviceConfig.SupplementaryGroups = [ "ipmiusers" ];
          serviceConfig.PrivateDevices = false;
        };
      };
    };
}
