# curiosity — bbaum-pc-7, an MSI Prestige N16 Flip AI+ (NVIDIA RTX Spark N1X, aarch64-linux):
# GNOME with ank's homes, secrets, tailscale and auto-updates, for working on the machine (and
# on neusis) from Linux.
#
# Hardware support comes from anvesana (github:leoank/anvesana): `nixosModules.n1x` (kernel,
# NVIDIA, sensor hub, audio) and `nixosModules.n1x-desktop` (refresh rate, power profiles,
# suspend, pen). What works and what does not: anvesana docs/n1x-linux.md. No generated
# hardware-configuration.nix (or nixos-facter): n1x covers the kernel, initrd modules and
# firmware, and the disk comes from disko.
#
# Two systems from this module (ADR-0024):
#   nixosConfigurations.curiosity   installed on the NVMe next to Windows (dual boot, anvesana
#                                   DOC-20261122-327b2e): disk layout in _curiosity/disko.nix,
#                                   btrfs on LUKS2 unlocked by the TPM. comin deploys this one.
#   curiosity-live                  the same system as a USB live disk (_curiosity/live.nix),
#                                   host key from SPARKDATA (ADR-0020), for recovery.
# ank's own key (the master identity) stays off this machine. curiosity has a user key of its
# own instead (curiosityUserKey, ank's ~/.ssh/id_ed25519 here): a system secret owned by ank,
# decrypted with the host key, that decrypts ank's home-manager secrets (users/ank:
# hosts/curiosity.nix) and logs in to his other machines (it is in his registry sshKeys).
# Install: docs/curiosity-install.md. After changing secrets or this host's key:
# `agenix rekey` on a machine with the master identity.
{ self, ... }:
let
  sparkdata = "/dev/disk/by-label/SPARKDATA";
in
{
  flake-file.inputs.anvesana = {
    url = "github:leoank/anvesana";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  flake-file.inputs.disko = {
    url = "github:nix-community/disko";
    inputs.nixpkgs.follows = "nixpkgs";
  };
  # bootvine: a live tree of the systemd jobs on the boot console, in place of scrolling logs.
  flake-file.inputs.bootvine = {
    url = "git+https://codeberg.org/wvhulle/bootvine";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.neusis.machines.curiosity = {
    system = "aarch64-linux";
    hostname = "curiosity";
    primaryUser = "ank";
    hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOfYdFYTNtLtHDh6fmPghuofCp3+YlzVFasqu4ydU9lT";
    modulesSpecialArgs = { inherit (self) inputs outputs; };
    userRegistries = [ self.neusis.registry.users.anklab ];
    initialHashedPassword = ../secrets/common/hashedInitialPassword.age;
    module =
      {
        inputs,
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [
          inputs.disko.nixosModules.disko
          ./_curiosity/disko.nix
          inputs.anvesana.nixosModules.n1x
          inputs.anvesana.nixosModules.n1x-desktop
          # anvesana's monitoring daemon on :9478, scraped by ghost001's metrics hub.
          inputs.anvesana.nixosModules.anvesana-monitor
          self.neusis.features.agnostic.anvesana-monitor
          self.neusis.features.agnostic.nix-settings
          self.neusis.features.agnostic.nix-pkgs
          inputs.agenix.nixosModules.default
          inputs.agenix-rekey.nixosModules.default
          self.nixosModules.secrets
          self.neusis.features.agnostic.distributed-builds
          self.nixosModules.tailscale
          self.neusis.features.agnostic.anklab_mesh
          inputs.comin.nixosModules.comin
          self.nixosModules.auto-update
          self.neusis.features.agnostic.auto-update
          # the lab's Ceph share through its SMB gateway
          self.nixosModules.smb-mount
          inputs.bootvine.nixosModules.default
          self.nixosModules.kanata
          # sandhi0 for ank's sandhi, its route and rule, and leoank's domain routed to its
          # DNS through resolved (users/ank/services/sandhi.nix, sandhi ADR-0010).
          inputs.sandhi.nixosModules.sandhi
          self.neusis.features.nixos.sandhi
          # ank's sandhi is on anklab-iroh here: its own names for that backend's peers
          { networking.sandhi.domains = [ "anklab-iroh.internal" ]; }
        ];

        # ---------------------------------------------------------------- boot
        # systemd-boot on the ESP Windows shares (300 MB, mounted at /efi); NixOS's kernels and
        # initrds on its own XBOOTLDR partition at /boot. systemd-boot lists Windows Boot Manager
        # from the ESP by itself. Since BIOS 111 Linux can write boot entries, so the install
        # registers its own and puts it first (anvesana DOC-20261122-327b2e, 2026-12-01).
        boot.loader.systemd-boot = {
          enable = true;
          xbootldrMountPoint = "/boot";
          configurationLimit = 10;
          # The firmware's own console mode is the panel's full resolution, where systemd-boot's
          # 8x16 font is tiny; mode 0 is the standard 80x25, drawn much larger.
          consoleMode = "0";
        };
        boot.loader.efi = {
          efiSysMountPoint = "/efi";
          canTouchEfiVariables = true;
        };
        # The TPM unlock (crypttab `tpm2-device=auto`, _curiosity/disko.nix) needs the systemd
        # initrd; bootvine runs in it too.
        boot.initrd.systemd.enable = true;
        # Swap in RAM; the @swap subvolume waits for a kernel with hibernation.
        zramSwap.enable = true;
        # Fingerprint sign-in: GDM (its gdm-fingerprint login next to the password one), the
        # lock screen, sudo and polkit, through fprintd; not the disk, whose TPM PIN is asked in
        # the initrd. The sensor, a Goodix 27c6:6090 (match-on-chip), is driven by libfprint's
        # goodixmoc only from upstream master (work item 783; nixpkgs' 1.94.10 lacks it), so
        # fprintd is built against master until a release has it. Windows Hello's prints live
        # beside Linux's on the chip without either seeing the other (EXP-20261201-gn4g57).
        # A fingerprint login leaves GNOME's keyring locked: sign in with the password once per
        # boot, and use the finger for the lock screen and sudo.
        services.fprintd = {
          enable = true;
          package = pkgs.fprintd.override {
            libfprint = pkgs.libfprint.overrideAttrs {
              version = "1.94.10-unstable-2026-11-19";
              src = pkgs.fetchFromGitLab {
                domain = "gitlab.freedesktop.org";
                owner = "libfprint";
                repo = "libfprint";
                rev = "0d4cdd5f15760ba2eee89a4d3af7ff0eb1dc8a57";
                hash = "sha256-7plndLfAVT1F0ATi7w5n51PI+JVipAuSTo6JDb9JAig=";
              };
              # nixpkgs' patches only add device IDs to 1.94.10
              patches = [ ];
              doCheck = false;
            };
          };
        };

        services.btrfs.autoScrub = {
          enable = true;
          fileSystems = [ "/" ];
        };
        services.fstrim.enable = true;

        # ACPI thermal zones 1 and 2 decay steadily and rise with load: they are not
        # temperatures, and zone 2 stays within any plausible range (anvesana
        # EXP-20261202-rff1ca), so the monitor leaves them out by name.
        services.anvesana-monitor.ignoreZones = [ "thermal_zone1" "thermal_zone2" ];

        # The firmware hides SSPM (NVDA8400) from _OSI("Windows 2022"); without it the USB and I2C
        # controllers do not probe. acpi_osi brings it back with no vendor tables involved.
        # `quiet` keeps kernel messages off the console under bootvine (below).
        boot.kernelParams = [
          ''acpi_osi="!Windows 2022"''
          "quiet"
        ];
        # NVIDIA's kernel config lacks some modules the NixOS initrd lists (as in anvesana).
        nixpkgs.overlays = [
          (final: prev: {
            makeModulesClosure = args: prev.makeModulesClosure (args // { allowMissing = true; });
          })
        ];
        boot.supportedFilesystems = [ "exfat" ];

        # Boot screen: bootvine (systemd initrd, so it starts there) instead of kernel messages.
        services.bootvine.enable = true;

        # Keys only: ank comes in with `ssh -A` over the tailnet, and port 22 is open on whatever
        # network the laptop joins.
        services.openssh = {
          enable = true;
          hostKeys = [
            {
              path = "/etc/ssh/ssh_host_ed25519_key";
              type = "ed25519";
            }
          ];
          settings = {
            PasswordAuthentication = false;
            KbdInteractiveAuthentication = false;
          };
        };

        # The data drive itself, for results and the live disk's keys; automount because N1X USB
        # enumerates late. Root only (0077): the drive holds the host key, which decrypts every
        # secret of this host, so no other user or service may read it.
        fileSystems."/mnt/sparkdata" = {
          device = sparkdata;
          fsType = "exfat";
          options = [
            "nofail"
            "x-systemd.automount"
            "uid=0"
            "gid=0"
            "fmask=0077"
            "dmask=0077"
          ];
        };
        # ank's sandhi identity on leoank (users/ank/services/sandhi.nix: sandhi-curiosity, ADR-0023),
        # kept in /var/lib/sandhi-ank; tmpfiles (sysinit, before any user session) gives it to
        # ank. The live disk restores it from SPARKDATA and saves it back (_curiosity/live.nix).
        systemd.tmpfiles.rules = [
          "d /var/lib/sandhi-ank 0700 ank users -"
          "Z /var/lib/sandhi-ank - ank users -"
        ];
        # ank's user key here, the one system secret his home needs: ~/.ssh/id_ed25519 links to it
        # (users/ank/hosts/curiosity.nix), so it decrypts his home-manager secrets (GitHub, atuin and
        # saarthi tokens, the signing and GitHub keys) and logs him in to his other machines.
        age.secrets.curiosityUserKey = {
          rekeyFile = ../secrets/ank/curiosityUserKey.age;
          owner = "ank";
          generator.script = self.neusis.lib.agenixGenerators.sshKey "ank@curiosity";
        };
        # GitHub's published host key, so the first `git@github.com` connection does not prompt.
        programs.ssh.knownHosts."github.com".publicKey =
          "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl";
        # A builder for the others (registry/builders/anklab.nix), but its own builds stay here:
        # Nix sends a derivation to any remote with a free slot before building locally, and its
        # only aarch64-linux peer is ghost001's two slow slots.
        neusis.services.build-client.enable = lib.mkForce false;

        # ---------------------------------------------------------------- desktop
        # kanata with rogue's custom.kbd (home-row mods, the space nav layer) on every keyboard.
        # Its F row stays as the board sends it: media keys, F1-F12 with Fn, swapped by the
        # firmware's Fn lock on Fn+Esc (EXP-20261203-hsfh03).
        neusis.services.kanata.enable = true;
        services.desktopManager.gnome.enable = true;
        # No auto-login on the installed system: the TPM unlocks the disk without a passphrase,
        # so the login screen is what stands between the laptop and ank's session.
        services.displayManager.gdm.enable = true;
        # rogue's wallpaper (ank's theming bundle; stylix's gnome target is off, so set it here).
        services.desktopManager.gnome.extraGSettingsOverrides =
          let
            wallpaper = "file://${../users/ank/desktop/_assets/wallpaper.jpg}";
          in
          ''
            [org.gnome.desktop.background]
            picture-uri='${wallpaper}'
            picture-uri-dark='${wallpaper}'

            [org.gnome.desktop.screensaver]
            picture-uri='${wallpaper}'

            # GNOME hides "Log Out" from the system menu on a machine with one user.
            [org.gnome.shell]
            always-show-log-out=true
          '';
        networking.networkmanager.enable = true;
        # systemd-resolved, with NetworkManager handing it each connection's DNS: per-domain
        # routing, which sandhi's DNS needs (sandhi ADR-0010), where resolvconf has none.
        services.resolved.enable = true;
        # eduroam with a University of Cambridge network access token minted for this laptop.
        # Settings from UIS's manual configuration page (help.uis.cam.ac.uk, "Connect to eduroam
        # wifi with other devices"): PEAP + MSCHAPv2, outer identity _token-public@cam.ac.uk, and
        # the server checked by CA (DigiCert Global Root G2, in the system bundle) and name, so the
        # token is never handed to a look-alike network. The token's username
        # (crsid+curiosity@cam.ac.uk) and password are the secret, as EDUROAM_IDENTITY and
        # EDUROAM_PASSWORD lines; NetworkManager gets them substituted into a root-only profile
        # under /run. Why: YouTube fails on the building's Vodafone Wi-Fi (anvesana
        # EXP-20261209-s25qna).
        age.secrets.curiosityEduroam.rekeyFile = ../secrets/ank/curiosityEduroam.age;
        networking.networkmanager.ensureProfiles = {
          environmentFiles = [ config.age.secrets.curiosityEduroam.path ];
          profiles.eduroam = {
            connection = {
              id = "eduroam";
              type = "wifi";
            };
            wifi = {
              ssid = "eduroam";
              mode = "infrastructure";
            };
            wifi-security.key-mgmt = "wpa-eap";
            "802-1x" = {
              eap = "peap;";
              phase2-auth = "mschapv2";
              anonymous-identity = "_token-public@cam.ac.uk";
              identity = "$EDUROAM_IDENTITY";
              password = "$EDUROAM_PASSWORD";
              ca-cert = "/etc/ssl/certs/ca-certificates.crt";
              domain-suffix-match = "token-public.wireless.cam.ac.uk";
            };
            ipv4.method = "auto";
            ipv6.method = "auto";
          };
        };
        programs.zsh.enable = true;
        # Accounts and passwords come from the config at every activation: with mutable users, a
        # password that failed to decrypt at boot (an ISO older than its secrets) stays locked even
        # after a deploy that decrypts it.
        users.mutableUsers = false;
        # root gets ank's password (the same agenix secret), for systemd's emergency and rescue
        # shells at the console: with root locked, a boot that stops in stage 2 (a failed mount,
        # say the ESP Windows shares) only says "the root account is locked". sshd takes no
        # passwords, so it is a console login only. The initrd's emergency shell stays off; a
        # stage-1 failure is the live disk's to repair.
        users.users.root.hashedPasswordFile = config.age.secrets.commonInitialHashedPassword.path;

        # ---------------------------------------------------------------- neusis services
        # LMB Ceph at /mnt/lmb/cephfs, mounted on first access. The password is the LMB account's
        # (the same file rogue's mail uses), as a system secret here: root reads it to write the
        # cifs credentials file.
        age.secrets.lmbPassword.rekeyFile = ../secrets/ank/mailMrclmb.age;
        neusis.services.smb-mount.mounts.lmb-cephfs = {
          server = "cephfs.lmb.internal";
          share = "cephfs";
          path = "kumar";
          user = "kumar";
          owner = "ank";
          passwordFile = config.age.secrets.lmbPassword.path;
          mountPoint = "/mnt/lmb/cephfs";
        };
        age.secrets.autoUpdateNotify.rekeyFile = ../secrets/common/auto-update-notify.age;
        neusis.services.auto-update.notify.environmentFile = config.age.secrets.autoUpdateNotify.path;
        # comin here also deploys heads signed on curiosity (pushed to testing-curiosity); added to
        # the registry signers, which are all every other host trusts. CI promotes only heads the
        # registry signers signed, so deploy/canary never moves to a commit signed here.
        neusis.services.auto-update.signers = [
          {
            principal = "ank@leoank.me";
            key = lib.concatStringsSep " " (
              lib.take 2 (lib.splitString " " (lib.fileContents ../secrets/ank/curiositySigningKey.pub))
            );
          }
        ];
        neusis.services.secrets = {
          enable = true;
          hostPubkey = self.neusis.machines.curiosity.hostPubkey;
          storageBaseDir = ../secrets/rekeyed;
          masterIdentities = [
            {
              # STRING path → read at `agenix rekey` time, never copied into the nix store.
              identity = "/Users/ank/.ssh/id_ed25519";
              pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFH40XzfXPtcTwJ8FHxHXCaEteylFOwtuw5TaY5CZ5NS ank@leoank.me";
            }
          ];
        };

        system.stateVersion = "26.05";
      };
  };

  perSystem =
    { system, lib, ... }:
    {
      # legacyPackages, not packages: every package is a `pkg-*` check, and CI must not build
      # the ISO (curiosity is in its deploy group's `notInCi`). `nix build .#curiosity-live` finds it here.
      legacyPackages = lib.optionalAttrs (system == "aarch64-linux") {
        curiosity-live =
          (self.nixosConfigurations.curiosity.extendModules {
            modules = [ ./_curiosity/live.nix ];
          }).config.system.build.isoImage;
      };
    };
}
