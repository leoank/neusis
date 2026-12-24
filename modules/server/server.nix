# What a shared machine that nobody sits at needs: it never sleeps, ssh takes keys only and never
# root, the firewall is on, and one user's session that runs out of memory comes back by itself.
#
# Set beside it, being the site's: the time zone and locale, the disks (`neusis.disk-layout`), the
# addresses (`neusis.static-network`), and who may do what (the lab's `access`).
{ ... }:
{
  flake.nixosModules.server =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.server;
      # sudo compares paths as they are written, without following links, and finds a command
      # through PATH: here, not in the store.
      sw = "/run/current-system/sw/bin";
    in
    {
      options.neusis.server = {
        enable = lib.mkEnableOption "the base of a shared server: no sleep, ssh by key only, a firewall";

        passwordlessDiagnostics = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Let administrators (`wheel`) run what reads the machine's state without a password:
            the journal and kernel log, the state of disks, pools and network, the hardware lists.
            For unattended use. Not for anyone else: several of these can change things or open a
            shell.
          '';
        };
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            systemd.targets = lib.genAttrs [ "sleep" "suspend" "hibernate" "hybrid-sleep" ] (_: {
              enable = false;
            });

            services.openssh = {
              enable = true;
              settings = {
                PermitRootLogin = "no";
                PasswordAuthentication = false;
                KbdInteractiveAuthentication = false;
                # a forwarded port is the server's own, not the network's
                GatewayPorts = "no";
                # for who asks for it (`ssh -X`): windows of the programs that run here
                X11Forwarding = true;
                # a reconnecting forward of a socket replaces the one left behind
                StreamLocalBindUnlink = "yes";
              };
            };
            networking.firewall.enable = true;
            networking.nftables.enable = true;

            # When the kernel's OOM killer takes a user's manager, everything of theirs that runs
            # under it (lingering services, agents) stays down until it is started again.
            systemd.services."user@".serviceConfig = {
              Restart = "on-failure";
              RestartSec = "5s";
            };

            # people come in from terminals the server does not have
            environment.enableAllTerminfo = true;
          }

          (lib.mkIf cfg.passwordlessDiagnostics {
            environment.systemPackages = [
              pkgs.dmidecode
              pkgs.nvme-cli
              pkgs.pciutils
              pkgs.smartmontools
            ];
            security.sudo.extraRules = [
              {
                groups = [ "wheel" ];
                commands =
                  map
                    (command: {
                      command = "${sw}/${command}";
                      options = [ "NOPASSWD" ];
                    })
                    (
                      [
                        "journalctl"
                        "dmesg"
                        "smartctl"
                        "nvme"
                        "lsblk"
                        "lspci"
                        "dmidecode"
                        "ip"
                      ]
                      ++ lib.optionals config.boot.swraid.enable [
                        "mdadm --detail *"
                        "mdadm --examine *"
                      ]
                      ++ lib.optionals config.boot.zfs.enabled [
                        # without arguments and with any: `*` asks for one
                        "zpool status"
                        "zpool status *"
                        "zpool list"
                        "zpool list *"
                        "zpool get *"
                        "zpool iostat"
                        "zpool iostat *"
                        "zfs list"
                        "zfs list *"
                        "zfs get *"
                      ]
                    );
              }
            ];
          })
        ]
      );
    };
}
