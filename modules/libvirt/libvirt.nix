# Virtual machines with libvirt, for the administrators of a machine. Managing libvirt is as good
# as being root (a domain can have any disk of the host), so the permission `virt` goes only to
# who also holds `sudo`: a lab that gives it to someone else does not evaluate, and polkit lets
# nobody outside `wheel` manage it.
{ self, ... }:
{
  flake.nixosModules.libvirt =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.libvirt;
      accounts = if config.neusis.lab == null then [ ] else config.neusis.lab.accounts;
      notAdmins = lib.filter (
        a: lib.elem "virt" a.permissions && !(lib.elem "sudo" a.permissions)
      ) accounts;
    in
    {
      imports = [ self.nixosModules.accounts ];

      options.neusis.libvirt = {
        enable = lib.mkEnableOption "libvirt and virt-manager, for administrators";

        iommu = lib.mkOption {
          type = lib.types.nullOr (
            lib.types.enum [
              "amd"
              "intel"
            ]
          );
          default = null;
          description = ''
            The processor whose IOMMU to turn on, for handing devices to a guest. The host's own
            devices pass it by (`iommu=pt`), so they keep their speed.
          '';
        };
      };

      config = lib.mkMerge [
        {
          neusis.access.permissions.virt = {
            description = "manage virtual machines (as good as root, so only with `sudo`)";
            groups = [
              "libvirtd"
              "qemu-libvirtd"
            ];
          };
        }

        (lib.mkIf cfg.enable {
          assertions = [
            {
              assertion = notAdmins == [ ];
              message = "neusis.libvirt: `virt` without `sudo` on `${config.networking.hostName}`: ${
                lib.concatMapStringsSep ", " (a: a.name) notAdmins
              }. Who manages virtual machines can become root, so give them `sudo` too, or neither";
            }
          ];

          environment.systemPackages = [ pkgs.virt-manager ];
          virtualisation.libvirtd = {
            enable = true;
            qemu.runAsRoot = false;
            onBoot = "ignore";
            onShutdown = "shutdown";
          };

          # The guests of libvirt's own network ask the host for their address and for names. libvirt
          # accepts that in a table of its own, which does not undo what the firewall's drops.
          networking.firewall.interfaces.virbr0 = {
            allowedTCPPorts = [ 53 ];
            allowedUDPPorts = [
              53
              67
            ];
          };

          # libvirt-guests may stop for ever: with libvirtd down, its virsh starts libvirtd by
          # socket, and that start waits for the very stop it was asked from. It held up a whole
          # switch once. A host with many or slow guests can raise it.
          systemd.services.libvirt-guests.serviceConfig.TimeoutStopSec = lib.mkDefault 300;

          security.polkit.extraConfig = lib.mkBefore ''
            polkit.addRule(function(action, subject) {
              if (action.id == "org.libvirt.unix.manage") {
                if (subject.user == "root" || subject.isInGroup("wheel")) {
                  return polkit.Result.YES;
                }
                return polkit.Result.NO;
              }
            });
          '';

          boot.kernelModules = lib.optional (cfg.iommu != null) "kvm-${cfg.iommu}";
          boot.kernelParams = lib.optionals (cfg.iommu != null) [
            "${cfg.iommu}_iommu=on"
            "iommu=pt"
          ];
        })
      ];
    };
}
