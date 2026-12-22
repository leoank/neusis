# Invariants of the real `curiosity` host: installed next to Windows (btrfs on LUKS2 with a TPM
# unlock, systemd-boot on the shared ESP) and, as `curiosity-live`, a live disk whose secrets
# all hang on the host key copied from SPARKDATA in the initrd: without it the boot stops
# rather than coming up with no password and no secrets.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      cfg = self.nixosConfigurations.curiosity.config;
      # the live disk, as legacyPackages.curiosity-live builds it
      live =
        (self.nixosConfigurations.curiosity.extendModules {
          modules = [ ../../machines/_curiosity/live.nix ];
        }).config;
      home = self.homeConfigurations."ank@curiosity".config;
      unit = live.boot.initrd.systemd.services.curiosity-host-key;
      script = live.boot.initrd.systemd.contents."/etc/curiosity-host-key.sh".text;
    in
    {
      tests.machine-curiosity = {
        # the backup to the lab: work directories only (the lab keeps personal data off its
        # storage), skipped rather than failed off the lab's networks, stamped only on success,
        # and off on the live disk.
        test-backup-lab = {
          expr =
            let
              job = cfg.services.restic.backups.lab;
              unit = cfg.systemd.services.restic-backups-lab.serviceConfig;
            in
            {
              inherit (job) paths repository runCheck;
              share = cfg.fileSystems."/mnt/lmb/teraraid".device;
              condition = unit ? ExecCondition;
              stamped = lib.hasSuffix "touch /var/lib/neusis-backup/lab" unit.ExecStartPost;
              alert = cfg.systemd.timers ? backup-lab-stale;
              liveOff = !live.systemd.timers.restic-backups-lab.enable;
            };
          expected = {
            paths = [
              "/home/ank/workspace"
              "/home/ank/Projects"
              "/home/ank/.claude"
            ];
            repository = "/mnt/lmb/teraraid/backups/curiosity";
            runCheck = true;
            share = "//nfs1.lmb.internal/teraraid3/kumar";
            condition = true;
            stamped = true;
            alert = true;
            liveOff = true;
          };
        };

        # ank's saarthi node: a user service pointed at ghost001's hub, offering the app a
        # shell on this machine (saarthi ADR-0054).
        test-saarthi-node = {
          expr =
            let
              line = lib.concatStringsSep " " (
                lib.toList home.systemd.user.services.saarthi-node.Service.ExecStart
              );
            in
            {
              hub = lib.hasInfix "--hub http://saarthi-hub:7700" line;
              name = lib.hasInfix "--name curiosity" line;
              terminal = lib.hasInfix "--terminal" line;
            };
          expected = {
            hub = true;
            name = true;
            terminal = true;
          };
        };

        # The desktop home: stylix's theme on GNOME and GTK (rogue keeps them off), the Iosevka
        # Nerd fonts where fontconfig finds them, brave with its extensions, and the apps.
        test-desktop-home = {
          expr = {
            gnome = home.stylix.targets.gnome.enable;
            gtk = home.stylix.targets.gtk.enable;
            fontconfig = home.fonts.fontconfig.enable;
            monospace = home.fonts.fontconfig.defaultFonts.monospace;
            iosevka = builtins.any (p: lib.hasInfix "iosevka-term" (p.name or "")) home.home.packages;
            brave = home.neusis.brave.enable && t.hasPkg "brave" home.home.packages;
            apps = map (n: t.hasPkg n home.home.packages) [
              "signal-desktop"
              "obsidian"
              "bitwarden-desktop"
            ];
            rogueGnome = self.homeConfigurations."ank@rogue".config.stylix.targets.gnome.enable;
            failed = t.failedAssertions home;
          };
          expected = {
            gnome = true;
            gtk = true;
            fontconfig = true;
            monospace = [ "IosevkaTerm Nerd Font Mono" ];
            iosevka = true;
            brave = true;
            apps = [
              true
              true
              true
            ];
            rogueGnome = false;
            failed = [ ];
          };
        };

        # A shell theme change reloads User Themes only when the running GNOME Shell has
        # loaded it, so a deploy that installs the extension does not fail the activation.
        test-gnome-theme-reload-tolerates-a-new-extension = {
          expr =
            let
              hook = home.xdg.dataFile."themes/Stylix/gnome-shell/gnome-shell.css".onChange;
            in
            {
              checksFirst = lib.hasInfix ''"$ge" info user-theme@gnome-shell-extensions.gcampax.github.com'' hook;
              noStylixActivator = !(lib.hasInfix "stylix-activate-gnome" hook);
              # no sourceless entry on rogue, where stylix writes no shell theme (it broke
              # darwin-rogue's evaluation and with it the gates)
              rogueHasNone =
                !(self.homeConfigurations."ank@rogue".config.xdg.dataFile
                  ? "themes/Stylix/gnome-shell/gnome-shell.css"
                );
            };
          expected = {
            checksFirst = true;
            noStylixActivator = true;
            rogueHasNone = true;
          };
        };

        # kitty keeps its decorations under GNOME, which gives a self-decorating Wayland client
        # no title bar or edges of its own; rogue keeps its titlebar-only.
        test-kitty-decorated-under-gnome = {
          expr = {
            curiosity = home.programs.kitty.settings.hide_window_decorations;
            rogue = self.homeConfigurations."ank@rogue".config.programs.kitty.settings.hide_window_decorations;
          };
          expected = {
            curiosity = "no";
            rogue = "titlebar-only";
          };
        };

        # comin follows rogue's canary branch (ADR-0029), not a branch of its own, and builds
        # each commit here: CI leaves curiosity out.
        test-comin-follows-canary = {
          expr = map (r: {
            branch = r.branches.main.name;
            testing = r.branches.testing.name;
          }) cfg.services.comin.remotes;
          expected = [
            {
              branch = "deploy/canary";
              testing = "testing-curiosity";
            }
          ];
        };

        # kanata with the shared custom.kbd on every keyboard (no devices: kanata finds them).
        test-kanata = {
          expr = {
            inherit (cfg.services.kanata) enable;
            keyboards = builtins.attrNames cfg.services.kanata.keyboards;
            cfgFile = toString cfg.services.kanata.keyboards.default.configFile;
            devices = cfg.services.kanata.keyboards.default.devices;
          };
          expected = {
            enable = true;
            keyboards = [ "default" ];
            cfgFile = toString ../../agnosticModules/kanata/custom.kbd;
            devices = [ ];
          };
        };

        # A live disk joins tailscale as a new device each boot; its offline predecessor is
        # deleted, not kept as curiosity-old-<timestamp>. The installed system keeps its state.
        test-tailscale-deletes-its-previous-boot = {
          expr = {
            inherit (cfg.neusis.services.tailscale.profiles.runxi) forceHostName;
            deleteOfflineConflicts = live.neusis.services.tailscale.profiles.runxi.deleteOfflineConflicts;
            shntnuDeletes = live.neusis.services.tailscale.profiles.shntnu.deleteOfflineConflicts;
            installedDeletes = cfg.neusis.services.tailscale.profiles.runxi.deleteOfflineConflicts;
            default = cfg.neusis.services.tailscale.defaultProfile;
            # anklab_mesh's runxi key; the saarthi node joins leoank with anklab's leoank key
            meshKey = baseNameOf cfg.age.secrets.runxiTsAuthKey.rekeyFile;
            saarthiKey = baseNameOf home.age.secrets.saarthiNodeTailnetKey.rekeyFile;
            # the scripts use runxi's devices:core client; the all-permission one stays on rogue
            scriptClient = baseNameOf cfg.neusis.services.tailscale.profiles.runxi.clientSecretFile;
            adminClients = builtins.filter (n: builtins.hasAttr n (cfg.age.secrets // home.age.secrets)) [
              "runxiTsClientId"
              "leoankTsClientId"
            ];
          };
          expected = {
            forceHostName = true;
            deleteOfflineConflicts = true;
            shntnuDeletes = true;
            installedDeletes = false;
            default = "runxi";
            meshKey = "runxiTsAuthKey.age";
            saarthiKey = "leoankTsAuthKey.age";
            scriptClient = "runxiDeviceTsClientSecret";
            adminClients = [ ];
          };
        };

        test-missing-host-key-stops-the-boot = {
          expr = {
            requiredBy = unit.requiredBy;
            beforeInitrdTarget = builtins.elem "initrd.target" unit.before;
            beforeActivation = builtins.elem "initrd-nixos-activation.service" unit.before;
            console = unit.serviceConfig.StandardOutput;
            # the emergency shell is reachable on the console
            emergencyAccess = live.boot.initrd.systemd.emergencyAccess;
            failsWithoutDrive = lib.hasInfix ''[ -e /dev/disk/by-label/SPARKDATA ] || fail "SPARKDATA not found"'' script;
            failsWithoutKey = lib.hasInfix ''fail "no $k on SPARKDATA"'' script;
            escapeHatch = lib.hasInfix "curiosity.nohostkey" script;
          };
          expected = {
            requiredBy = [ "initrd.target" ];
            beforeInitrdTarget = true;
            beforeActivation = true;
            console = "journal+console";
            emergencyAccess = true;
            failsWithoutDrive = true;
            failsWithoutKey = true;
            escapeHatch = true;
          };
        };

        # A builder for the others, but its own builds stay local (its only aarch64-linux peer
        # is ghost001's two slow slots).
        # The kernel's -dev output rides on the live image, so building an out-of-tree
        # module after a fresh boot doesn't recompile the whole kernel to get it back.
        test-kernel-dev-on-the-image = {
          expr = map (p: p.outputName or "out") (
            builtins.filter (
              p: (p.pname or "") == live.boot.kernelPackages.kernel.pname
            ) live.system.extraDependencies
          );
          expected = [ "dev" ];
        };

        test-serves-builds-but-keeps-its-own-local = {
          expr = {
            server = cfg.neusis.services.build-server.enable;
            client = cfg.neusis.services.build-client.enable;
            distributed = cfg.nix.distributedBuilds;
            buildMachines = cfg.nix.buildMachines;
          };
          expected = {
            server = true;
            client = false;
            distributed = false;
            buildMachines = [ ];
          };
        };

        # atuin sync: the shared key and session at atuin's own paths (18.15 reads the key
        # from key_path and imports the legacy session file into meta.db), and the daemon
        # waits for agenix, so atuin never makes a key of its own first.
        test-atuin-shares-the-key-and-session = {
          expr =
            let
              h = cfg.home-manager.users.ank;
            in
            {
              key = h.age.secrets.atuinKey.path;
              session = h.age.secrets.atuinSession.path;
              keyFile = baseNameOf h.age.secrets.atuinKey.rekeyFile;
              sessionFile = baseNameOf h.age.secrets.atuinSession.rekeyFile;
              keyPathSetting = h.programs.atuin.settings ? key_path;
              daemonAfterAgenix = builtins.elem "agenix.service" h.systemd.user.services.atuin-daemon.Unit.After;
            };
          expected = {
            key = "/home/ank/.local/share/atuin/key";
            session = "/home/ank/.local/share/atuin/session";
            keyFile = "atuinKey.age";
            sessionFile = "atuinSession.age";
            keyPathSetting = false;
            daemonAfterAgenix = true;
          };
        };

        # Immutable users: ank's password comes from the agenix secret at every activation.
        test-password-from-the-host-key-secret = {
          expr = {
            mutable = cfg.users.mutableUsers;
            passwordFile =
              cfg.users.users.ank.hashedPasswordFile == cfg.age.secrets.commonInitialHashedPassword.path;
            # root too, for the stage-2 emergency shell at the console; sshd takes no passwords
            rootPasswordFile =
              cfg.users.users.root.hashedPasswordFile == cfg.age.secrets.commonInitialHashedPassword.path;
            sshPasswords = cfg.services.openssh.settings.PasswordAuthentication;
            initrdEmergency = cfg.boot.initrd.systemd.emergencyAccess;
            failed = t.failedAssertions cfg;
          };
          expected = {
            mutable = false;
            passwordFile = true;
            rootPasswordFile = true;
            sshPasswords = false;
            initrdEmergency = false;
            failed = [ ];
          };
        };

        # sandhi (users/ank/services/sandhi.nix, ADR-0021): curiosity on leoank as `sandhi-curiosity`;
        # it starts after the agenix user unit decrypts the key a first join needs, and the
        # home-manager ssh config includes the `*.leoank` block. Its identity outlives the
        # live disk's reboots on SPARKDATA (ADR-0023): not ephemeral, kept in
        # /var/lib/sandhi-ank, restored by the initrd, given to ank by tmpfiles, saved back
        # by a path unit.
        # sandhi's TUN (sandhi ADR-0010): sandhi0 owned by ank, leoank's domain routed through
        # resolved to sandhi's DNS, and the daemon told to open the device.
        test-sandhi-tun = {
          expr = {
            tun = home.services.sandhi.tun;
            owner = cfg.systemd.network.netdevs."50-sandhi0".tunConfig.User;
            inherit (cfg.systemd.network.networks."50-sandhi0") dns domains;
            resolved = cfg.services.resolved.enable;
            # NetworkManager leaves the device to networkd, whose wait-online would wait on
            # nothing and fail every switch
            unmanaged = cfg.networking.networkmanager.unmanaged;
            networkdWaitOnline = cfg.systemd.network.wait-online.enable;
          };
          expected = {
            tun = {
              device = "sandhi0";
              helper = null;
            };
            owner = "ank";
            dns = [ "127.0.0.1:53053" ];
            domains = [
              "~tail73031.ts.net"
              "~leoank.internal"
              "~anklab-iroh.internal"
            ];
            resolved = true;
            unmanaged = [ "interface-name:sandhi0" ];
            networkdWaitOnline = false;
          };
        };

        test-sandhi = {
          expr =
            let
              b = home.services.sandhi.backends;
              u = home.systemd.user.services.sandhi.Unit;
            in
            {
              leoank = {
                inherit (b.leoank) forwards domains;
                inherit (b.leoank.tailnet) hostname authKeyFile ephemeral;
              };
              backends = builtins.attrNames b;
              # anklab-iroh, the iroh backend: its key a home secret of curiosity's own
              iroh = {
                inherit (b.anklab-iroh.iroh) keyFile relay;
                key = home.age.secrets.sandhiIrohKey.rekeyFile;
              };
              onPath = t.hasPkg "sandhi" home.home.packages;
              sshInclude = home.home.file.".ssh/config.d/sandhi".text;
              key = home.age.secrets.sandhiLeoankTsAuthKey.rekeyFile;
              after = u.After;
              sshIncludes =
                home.programs.ssh.enable && builtins.elem "config.d/sandhi" home.programs.ssh.includes;
              failed = t.failedAssertions home;
              stateDir = home.services.sandhi.stateDir;
              tmpfiles = builtins.filter (lib.hasInfix "sandhi") cfg.systemd.tmpfiles.rules;
              restore = lib.hasInfix "install -m 0600 \"$s\" /sysroot/var/lib/sandhi-ank/leoank/tailscaled.state" script;
              saveOn = live.systemd.paths.sandhi-state-save.pathConfig.PathChanged;
              saveTo = lib.hasInfix "dst=/mnt/sparkdata/config/curiosity/sandhi/leoank" live.systemd.services.sandhi-state-save.script;
              saveAtBoot = live.systemd.services.sandhi-state-save.wantedBy;
              # installed: /var/lib is on the disk, nothing to save
              installedSaves = cfg.systemd.services ? sandhi-state-save;
            };
          expected = {
            leoank = {
              forwards = [
                {
                  port = 22;
                  to = "127.0.0.1:22";
                  protocol = "tcp";
                }
              ]
              # mosh-server's ports
              ++ map (port: {
                inherit port;
                to = "127.0.0.1:${toString port}";
                protocol = "udp";
              }) (lib.range 60001 60010);
              domains = [ "tail73031.ts.net" ];
              hostname = "sandhi-curiosity";
              authKeyFile = home.age.secrets.sandhiLeoankTsAuthKey.path;
              ephemeral = false;
            };
            backends = [
              "anklab-iroh"
              "leoank"
            ];
            iroh = {
              keyFile = home.age.secrets.sandhiIrohKey.path;
              relay = "https://sandhi-iroh.leoank.me/";
              key = ../../secrets/ank/curiositySandhiIrohKey.age;
            };
            onPath = true;
            sshInclude = ''
              Host *.leoank *.anklab-iroh *.tail73031.ts.net
                ProxyCommand ${lib.getExe home.services.sandhi.package} connect %h %p
            '';
            key = ../../secrets/anklab/leoankTsAuthKey.age;
            after = [ "agenix.service" ];
            sshIncludes = true;
            failed = [ ];
            stateDir = "/var/lib/sandhi-ank";
            tmpfiles = [
              "d /var/lib/sandhi-ank 0700 ank users -"
              "Z /var/lib/sandhi-ank - ank users -"
            ];
            restore = true;
            saveOn = "/var/lib/sandhi-ank/leoank/tailscaled.state";
            saveTo = true;
            saveAtBoot = [ "multi-user.target" ];
            installedSaves = false;
          };
        };

        # Installed next to Windows (_curiosity/disko.nix): btrfs subvolumes on LUKS2 that the
        # TPM unlocks, the ESP Windows shares at /efi with only the boot loader on it, NixOS's
        # kernels on XBOOTLDR at /boot, zram and no disk swap (the N1X kernel cannot hibernate).
        test-installed-disk-and-boot = {
          expr = {
            root = {
              inherit (cfg.fileSystems."/") device fsType;
              subvol = builtins.elem "subvol=@root" cfg.fileSystems."/".options;
            };
            subvolumes = lib.sort lib.lessThan (
              lib.concatMap (o: lib.optional (lib.hasPrefix "subvol=" o) o) (
                lib.concatMap (f: f.options) (
                  lib.filter (f: f.device == "/dev/mapper/cryptroot") (lib.attrValues cfg.fileSystems)
                )
              )
            );
            luks = {
              inherit (cfg.boot.initrd.luks.devices.cryptroot) device crypttabExtraOpts allowDiscards;
            };
            esp = cfg.fileSystems."/efi".device;
            boot = cfg.fileSystems."/boot".device;
            loader = {
              inherit (cfg.boot.loader.systemd-boot) enable xbootldrMountPoint;
              inherit (cfg.boot.loader.efi) efiSysMountPoint canTouchEfiVariables;
            };
            zram = cfg.zramSwap.enable;
            swapDevices = cfg.swapDevices;
            # the TPM unlocks the disk, so the login screen guards the session
            autoLogin = cfg.services.displayManager.autoLogin.enable;
            failed = t.failedAssertions cfg;
          };
          expected = {
            root = {
              device = "/dev/mapper/cryptroot";
              fsType = "btrfs";
              subvol = true;
            };
            subvolumes = [
              "subvol=@home"
              "subvol=@log"
              "subvol=@nix"
              "subvol=@root"
              "subvol=@swap"
            ];
            luks = {
              device = "/dev/disk/by-partlabel/disk-nvme-root";
              crypttabExtraOpts = [ "tpm2-device=auto" ];
              allowDiscards = true;
            };
            esp = "/dev/disk/by-partuuid/4756e714-769d-448d-8e8d-a34aec27080a";
            boot = "/dev/disk/by-partlabel/disk-nvme-xbootldr";
            loader = {
              enable = true;
              xbootldrMountPoint = "/boot";
              efiSysMountPoint = "/efi";
              canTouchEfiVariables = true;
            };
            zram = true;
            swapDevices = [ ];
            autoLogin = false;
            failed = [ ];
          };
        };

        # The Windows partitions keep the GUIDs, names, types and attributes they have on the
        # disk, and the partition numbers match it, so disko's create step cannot retype or
        # rename one of them (sgdisk falls back to setting these values on a partition that
        # exists).
        test-windows-partitions-as-on-disk = {
          expr =
            lib.mapAttrs
              (_: p: {
                inherit (p)
                  uuid
                  label
                  type
                  attributes
                  ;
                number = p._index;
              })
              (
                lib.filterAttrs (
                  n: _:
                  builtins.elem n [
                    "esp"
                    "msr"
                    "windows"
                    "winre"
                    "bios-rvy"
                  ]
                ) cfg.disko.devices.disk.nvme.content.partitions
              );
          expected = {
            esp = {
              uuid = "4756e714-769d-448d-8e8d-a34aec27080a";
              label = "EFI system partition";
              type = "EF00";
              attributes = [ ];
              number = 1;
            };
            msr = {
              uuid = "1d1c182c-4b51-4776-9400-41cee53abcf2";
              label = "Microsoft reserved partition";
              type = "0C01";
              attributes = [ ];
              number = 2;
            };
            windows = {
              uuid = "19870b72-8dfd-4af5-bc1a-5c649e1679a9";
              label = "Basic data partition";
              type = "0700";
              attributes = [ ];
              number = 3;
            };
            winre = {
              uuid = "e34a5960-e9f7-45f9-9d3b-3144956cc6b7";
              label = "Basic data partition";
              type = "2700";
              attributes = [
                0
                63
              ];
              number = 4;
            };
            bios-rvy = {
              uuid = "73a337fd-ab62-4e87-93c4-870397b0cc43";
              label = "Basic data partition";
              type = "2700";
              attributes = [
                0
                63
              ];
              number = 5;
            };
          };
        };

        # Fingerprint sign-in through fprintd built on libfprint master (the Goodix 27c6:6090 is
        # only there): GDM's gdm-fingerprint login, sudo and polkit; GDM's password login stays
        # password-only. And systemd-boot's menu in the large 80x25 text mode.
        test-fingerprint-and-boot-menu = {
          expr = {
            fprintd = cfg.services.fprintd.enable;
            libfprint =
              let
                lp = lib.findFirst (
                  p: (p.pname or "") == "libfprint"
                ) null cfg.services.fprintd.package.buildInputs;
              in
              lp.version;
            gdmFingerprint = cfg.security.pam.services ? gdm-fingerprint;
            sudo = cfg.security.pam.services.sudo.fprintAuth;
            polkit = cfg.security.pam.services.polkit-1.fprintAuth;
            consoleMode = cfg.boot.loader.systemd-boot.consoleMode;
            # "Log Out" in the system menu, which GNOME hides with a single user
            logOut = lib.hasInfix "[org.gnome.shell]\nalways-show-log-out=true" cfg.services.desktopManager.gnome.extraGSettingsOverrides;
          };
          expected = {
            fprintd = true;
            libfprint = "1.94.10-unstable-2026-11-19";
            gdmFingerprint = true;
            sudo = true;
            polkit = true;
            consoleMode = "0";
            logOut = true;
          };
        };

        # The live disk is the installed system made into an ISO: no disko mounts, no boot
        # loader of its own, and no comin, which deploys the installed system and would switch
        # the stick to a disk layout it does not have.
        test-live-disk = {
          expr = {
            root = live.fileSystems."/".fsType;
            luks = live.boot.initrd.luks.devices;
            systemdBoot = live.boot.loader.systemd-boot.enable;
            comin = live.services.comin.enable;
            autoLogin = live.services.displayManager.autoLogin.enable;
            installedComin = cfg.services.comin.enable;
            failed = t.failedAssertions live;
          };
          expected = {
            root = "tmpfs";
            luks = { };
            systemdBoot = false;
            comin = false;
            autoLogin = true;
            installedComin = true;
            failed = [ ];
          };
        };
      };
    };
}
