# Invariants of the real `ghost001` host (first NixOS host, on OCI) and
# the `ank@ghost001` home: identity, the pre-generated host key, the
# oci-guest layout matching the base image, services, users, policy.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      cfg = self.nixosConfigurations.ghost001.config;
      home = self.homeConfigurations."ank@ghost001".config;
      m = self.neusis.machines.ghost001;
      base = (self.neusis.lib.cloud.mkOciBaseImage { system = "aarch64-linux"; }).nixosConfig;

      # "ssh-ed25519 AAAA… comment" → "ssh-ed25519 AAAA…"
      keyOf = s: lib.concatStringsSep " " (lib.take 2 (lib.splitString " " (lib.removeSuffix "\n" s)));
      bootstrapPub = keyOf (builtins.readFile ../../secrets/bootstrap/ghost001/etc/ssh/ssh_host_ed25519_key.pub);
    in
    {
      tests.machine-ghost001 = {
        test-identity = {
          expr = {
            host = cfg.networking.hostName;
            platform = cfg.nixpkgs.hostPlatform.system;
            hostPubkey = cfg.neusis.services.secrets.hostPubkey == m.hostPubkey;
            # the key pushed at bootstrap is the one agenix rekeys for
            bootstrapKeyMatches = bootstrapPub == m.hostPubkey;
            rekeyDir = lib.hasSuffix "/modules/secrets/rekeyed/ghost001" (toString cfg.age.rekey.localStorageDir);
          };
          expected = {
            host = "ghost001";
            platform = "aarch64-linux";
            hostPubkey = true;
            bootstrapKeyMatches = true;
            rekeyDir = true;
          };
        };

        # Base image → host `nixos-rebuild switch` keeps the disk layout
        # and bootloader (the invariant from spec §4.4).
        test-disk-layout-matches-the-base-image = {
          expr =
            let
              layout = c: {
                root = c.fileSystems."/";
                esp = c.fileSystems."/boot".device;
                grub = {
                  inherit (c.boot.loader.grub) device efiSupport efiInstallAsRemovable;
                };
                grow = c.boot.growPartition;
              };
            in
            {
              same = layout cfg == layout base;
              # host-only: no IMDS key fetching after bootstrap
              imds = cfg.systemd.services ? fetch-ssh-keys;
            };
          expected = {
            same = true;
            imds = false;
          };
        };

        # Application state lives on the stack's data volume, by label,
        # and its absence must not block boot.
        test-data-volume-on-srv = {
          expr = {
            device = cfg.fileSystems."/srv".device;
            fsType = cfg.fileSystems."/srv".fsType;
            nofail = builtins.elem "nofail" cfg.fileSystems."/srv".options;
          };
          expected = {
            device = "/dev/disk/by-label/data";
            fsType = "ext4";
            nofail = true;
          };
        };

        test-state-versions-are-pinned = {
          expr = {
            system = cfg.system.stateVersion;
            homeIntegrated = cfg.home-manager.users.ank.home.stateVersion;
            homeStandalone = home.home.stateVersion;
          };
          expected = {
            system = "26.05";
            homeIntegrated = "25.11";
            homeStandalone = "25.11";
          };
        };

        test-users-and-homes = {
          expr = {
            hmUsers = builtins.attrNames cfg.home-manager.users;
            ankShell = lib.getName cfg.users.users.ank.shell;
            ankWheel = builtins.elem "wheel" cfg.users.users.ank.extraGroups;
            ankPassword = cfg.users.users.ank.hashedPasswordFile == cfg.age.secrets.commonInitialHashedPassword.path;
            rootKeyOnly = cfg.services.openssh.settings.PermitRootLogin;
            standaloneHome = home.home.homeDirectory;
            kalam = t.hasPkg "nixvim" home.home.packages;
            neusisCli = t.hasPkg "neusis" home.home.packages;
          };
          expected = {
            hmUsers = [ "ank" ];
            ankShell = "zsh";
            ankWheel = true;
            ankPassword = true;
            rootKeyOnly = "prohibit-password";
            standaloneHome = "/home/ank";
            kalam = true;
            neusisCli = true;
          };
        };

        # ank's `server` bundle: no toolchains, TeX, terminal GUIs, extra agent CLIs or
        # Playwright on the 50 GB root; kitty's terminfo stays for SSH from kitty.
        test-lean-server-home = {
          expr =
            let
              h = cfg.home-manager.users.ank;
              names = t.pkgNames h.home.packages;
            in
            {
              workstationOnly = lib.filter (n: builtins.elem n names) [
                "cargo"
                "rustc"
                "clang"
                "clang-tools"
                "texlive"
                "sioyek"
                "wezterm"
                "gemini"
                "agy"
                "opencode"
                "pi"
              ];
              kittyApp = h.programs.kitty.enable;
              kittyTerminfo = lib.any (p: lib.getName p == "kitty" && p.outputName or "" == "terminfo") h.home.packages;
              playwright = h.neusis.agent-harness.tools.claude.mcpServers ? playwright;
              claude = h.neusis.agent-harness.tools.claude.enable;
              cli = lib.all (n: builtins.elem n names) [
                "bat"
                "ripgrep"
                # comin's builds live in nom (journalctl on NixOS)
                "comin-watch"
              ];
            };
          expected = {
            workstationOnly = [ ];
            kittyApp = false;
            kittyTerminfo = true;
            playwright = false;
            claude = true;
            cli = true;
          };
        };

        test-services = {
          expr = {
            tailscale = cfg.neusis.services.tailscale.enable;
            defaultMesh = cfg.neusis.services.tailscale.defaultProfile;
            # anklab_mesh: the runxi key from secrets/anklab
            meshKey = baseNameOf cfg.age.secrets.runxiTsAuthKey.rekeyFile;
            # the saarthi hub's own identity on leoank, readable by the service
            hubTailnets = lib.mapAttrs (_: t: t.authKeyFile) cfg.services.saarthi-hub.tailnets;
            hubTailnetKey = {
              file = baseNameOf cfg.age.secrets.saarthiHubTailnetKey.rekeyFile;
              inherit (cfg.age.secrets.saarthiHubTailnetKey) owner;
            };
            hubName = cfg.services.saarthi-hub.tailnetHostname;
            # the all-permission tailnet clients stay on rogue
            adminClients = builtins.filter (n: builtins.hasAttr n (cfg.age.secrets // (home.age.secrets or { }))) [
              "runxiTsClientId"
              "leoankTsClientId"
            ];
            buildServer = cfg.neusis.services.build-server.enable;
            # offloads to the lab builders, never to itself
            buildsOffloadTo = map (b: b.hostName) (t.seededBuilders cfg);
            sshd = cfg.services.openssh.enable;
            flakes = lib.hasInfix "flakes" cfg.nix.extraOptions;
            # cloudflared connector fed by the agenix tunnel token
            tunnel = cfg.neusis.services.cloudflare-tunnel.enable;
            tunnelToken = cfg.neusis.services.cloudflare-tunnel.tokenFile == cfg.age.secrets.cfTunnelToken.path;
            # leoank's peer relay with its port open (EXP-20261211-kdyfte); the own derper was
            # tried and removed (EXP-20261214-ed8pcx): nothing public on 3478; 443 and UDP 7842
            # are sandhi's iroh relay (users/ank/services/sandhi.nix)
            leoankRelay = cfg.systemd.services ? tailscale-relay-leoank;
            derper = cfg.systemd.services ? leoank-derper;
            publicTcp = cfg.networking.firewall.allowedTCPPorts;
            publicUdp = cfg.networking.firewall.allowedUDPPorts;
            # GC during builds on the 100 GB root
            inherit (cfg.nix.settings) min-free max-free;
            # builds stay off /srv, where they stalled the hub's SQLite (EXP-20261207-mpedww)
            buildsOffSrv = !(cfg.nix.settings ? build-dir);
            gc = {
              inherit (cfg.nix.gc) automatic dates options;
            };
            # alerts through auto-update's channels
            diskAlert = {
              inherit (cfg.neusis.services.disk-alert) enable mounts;
              sameCredentials =
                cfg.neusis.services.disk-alert.notify.environmentFile == cfg.age.secrets.autoUpdateNotify.path;
            };
          };
          expected = {
            tailscale = true;
            defaultMesh = "runxi";
            meshKey = "runxiTsAuthKey.age";
            hubTailnets.leoank = "/run/agenix/saarthiHubTailnetKey";
            hubTailnetKey = {
              file = "leoankTsAuthKey.age";
              owner = "saarthi-hub";
            };
            hubName = "saarthi-hub";
            adminClients = [ ];
            buildServer = true;
            buildsOffloadTo = [
              "spirit"
              "oppy"
              "rogue"
            ];
            sshd = true;
            flakes = true;
            tunnel = true;
            tunnelToken = true;
            leoankRelay = true;
            derper = false;
            publicTcp = [
              22
              443
            ];
            publicUdp = [
              7842
              40000
              41641
            ];
            min-free = 5 * 1024 * 1024 * 1024;
            max-free = 15 * 1024 * 1024 * 1024;
            buildsOffSrv = true;
            gc = {
              automatic = true;
              dates = [ "daily" ];
              options = "--delete-older-than 3d";
            };
            diskAlert = {
              enable = true;
              mounts = {
                "/" = 85;
                "/boot" = 60;
                "/srv" = 85;
              };
              sameCredentials = true;
            };
          };
        };

        # The hub's VictoriaMetrics stores on the data volume, as a fixed user that owns it,
        # and needs /srv mounted to start.
        test-victoriametrics-on-srv = {
          expr =
            let
              s = cfg.systemd.services.victoriametrics;
              args = lib.filter (lib.hasPrefix "-storageDataPath=") (
                lib.splitString " " (builtins.replaceStrings [ "'" ] [ "" ] s.serviceConfig.ExecStart)
              );
            in
            {
              # the module's path first, ours last (the one that wins)
              storage = lib.last args;
              requiresSrv = s.unitConfig.RequiresMountsFor;
              inherit (s.serviceConfig)
                DynamicUser
                User
                Group
                ;
              # DynamicUser's ProtectSystem=strict would make /srv read-only
              readWritePaths = s.serviceConfig ? ReadWritePaths;
              systemUser = cfg.users.users.victoriametrics.isSystemUser;
              # pinned, so a new root disk keeps the owner of what is on /srv
              ids = {
                inherit (cfg.users.users.victoriametrics) uid;
                inherit (cfg.users.groups.victoriametrics) gid;
              };
              # made by the unit, as root, once /srv is mounted
              dirMade = lib.any (
                c: lib.hasPrefix "+" c && lib.hasSuffix "install -d -m 0700 -o victoriametrics -g victoriametrics /srv/victoriametrics" c
              ) s.serviceConfig.ExecStartPre;
            };
          expected = {
            storage = "-storageDataPath=/srv/victoriametrics";
            requiresSrv = "/srv";
            DynamicUser = false;
            User = "victoriametrics";
            Group = "victoriametrics";
            ids = {
              uid = 992;
              gid = 990;
            };
            readWritePaths = false;
            systemUser = true;
            dirMade = true;
          };
        };

        # ank's saarthi node on ghost001: a user service pointed at the hub on the same
        # host, its token a system secret owned by ank, kept running by linger.
        test-saarthi-node = {
          expr =
            let
              s = home.systemd.user.services.saarthi-node;
              line = lib.concatStringsSep " " (lib.toList s.Service.ExecStart);
            in
            {
              hub = lib.hasInfix "--hub http://127.0.0.1:7700" line;
              name = lib.hasInfix "--name ghost001" line;
              # a shell from the app (saarthi ADR-0054)
              terminal = lib.hasInfix "--terminal" line;
              token = lib.hasInfix "--token-file /run/agenix/saarthiGhost001NodeToken" line;
              tokenOwner = cfg.age.secrets.saarthiGhost001NodeToken.owner;
              linger = cfg.users.users.ank.linger;
              # saarthi refuses to start without its spawn root
              spawnRoot = lib.elem "d /home/ank/workspace 0755 ank users -" cfg.systemd.tmpfiles.rules;
              claude = home.programs.claude-code.enable;
              # `saarthi ctl` and `saarthi tui` reach the local hub with their own token
              ctl = home.xdg.configFile."saarthi/ctl.toml".text;
              ctlTokenOwner = cfg.age.secrets.saarthiGhost001ClientToken.owner;
            };
          expected = {
            hub = true;
            name = true;
            terminal = true;
            token = true;
            tokenOwner = "ank";
            linger = true;
            spawnRoot = true;
            claude = true;
            ctl = ''
              hub = "http://127.0.0.1:7700"
              direct = true
              token_file = "/run/agenix/saarthiGhost001ClientToken"
            '';
            ctlTokenOwner = "ank";
          };
        };

        # yajna's hub (yajna ADR-0050) as ank's user service, on loopback where sandhi forwards
        # leoank's 7465, kept running by linger
        test-yajna-hub = {
          expr =
            let
              s = home.systemd.user.services.yajna-hub;
            in
            {
              command = lib.drop 1 (lib.splitString " " (lib.concatStringsSep " " (lib.toList s.Service.ExecStart)));
              restart = s.Service.Restart;
              onPath = t.hasPkg "yajna" home.home.packages;
            };
          expected = {
            command = [
              "hub"
              "run"
              "--listen"
              "127.0.0.1:7465"
            ];
            restart = "on-failure";
            onPath = true;
          };
        };

        # ank's atuin syncs with the shared key and session, system secrets linked where
        # atuin looks, since ghost001's home has no secrets bundle.
        test-atuin-shares-key-and-session = {
          expr = {
            atuin = home.programs.atuin.enable;
            key = { inherit (cfg.age.secrets.atuinKey) path owner; };
            session = { inherit (cfg.age.secrets.atuinSession) path owner; };
            # agenix would make the directory root's, and atuin could not write its database
            dirOwnedByAnk = lib.elem "d /home/ank/.local/share/atuin 0700 ank users -" cfg.systemd.tmpfiles.rules;
          };
          expected = {
            atuin = true;
            dirOwnedByAnk = true;
            key = {
              path = "/home/ank/.local/share/atuin/key";
              owner = "ank";
            };
            session = {
              path = "/home/ank/.local/share/atuin/session";
              owner = "ank";
            };
          };
        };

        # The saarthi hub records on the data volume and pushes through a
        # self-hosted ntfy, reachable over the tailnet only.
        test-saarthi-hub = {
          expr =
            let
              e = cfg.systemd.services.saarthi-hub.serviceConfig.ExecStart;
            in
            {
              hub = cfg.services.saarthi-hub.enable;
              oldHub = cfg.systemd.services ? rc2s2-hub;
              migrates = cfg.systemd.services.saarthi-hub.serviceConfig.ExecStartPre != [ ];
              dbOnSrv = lib.hasInfix "--db /srv/saarthi/hub.db" e;
              tokensFromAgenix =
                lib.hasInfix "--node-tokens ${cfg.age.secrets.saarthiNodeTokens.path}" e
                && lib.hasInfix "--client-tokens ${cfg.age.secrets.saarthiClientTokens.path}" e;
              ntfy = cfg.services.ntfy-sh.enable;
              ntfyLocalTopic = lib.hasInfix "--ntfy http://127.0.0.1:2586/saarthi" e;
              claudeTokens = lib.hasInfix "--claude-tokens ${cfg.age.secrets.saarthiClaudeTokens.path}" e;
              secretsKey = lib.hasInfix "--secrets-key-file ${cfg.age.secrets.saarthiSecretsKey.path}" e;
              # the admin page's origin: passkeys are bound to it, so it must not drift
              adminOrigin = lib.hasInfix "--admin-origin https://ghost001.tail27b080.ts.net:7701" e;
              # Neither the hub nor ntfy opens a host port: tailnet only.
              noOpenPorts =
                !(builtins.elem 7700 (cfg.networking.firewall.allowedTCPPorts or [ ]))
                && !(builtins.elem 2586 (cfg.networking.firewall.allowedTCPPorts or [ ]));
            };
          expected = {
            hub = true;
            oldHub = false;
            migrates = true;
            dbOnSrv = true;
            tokensFromAgenix = true;
            ntfy = true;
            ntfyLocalTopic = true;
            claudeTokens = true;
            secretsKey = true;
            adminOrigin = true;
            noOpenPorts = true;
          };
        };

        # Enrolled in auto-updates in the stable group: comin polls
        # deploy/stable (a day behind rogue's canary) and testing-ghost001,
        # trusts only the registry signers, emails failures through the
        # notify secret, and a manual switch first runs the switch check.
        test-auto-update = {
          expr = {
            inherit (cfg.services.comin) enable;
            remotes = map (r: {
              inherit (r) url;
              branch = r.branches.main.name;
              testing = r.branches.testing.name;
              period = r.poller.period;
            }) cfg.services.comin.remotes;
            signers =
              cfg.services.comin.sshAllowedSignersPath != null
              && cfg.neusis.services.auto-update.signers == self.neusis.registry.signers.anklab;
            notify = cfg.neusis.services.auto-update.notify.environmentFile;
            emailTo = cfg.neusis.services.auto-update.notify.emailTo;
            switchCheck = cfg.system.preSwitchChecks ? neusis-auto-update;
          };
          expected = {
            enable = true;
            remotes = [
              {
                url = "https://github.com/leoank/neusis.git";
                branch = "deploy/stable";
                testing = "testing-ghost001";
                period = 60;
              }
            ];
            signers = true;
            notify = "/run/agenix/autoUpdateNotify";
            emailTo = [ "leoank98@gmail.com" ];
            switchCheck = true;
          };
        };

        # nitya's server (features/nixos/nitya-server.nix, nitya ADR-0016): `nitya` on leoank,
        # the leoank key and the delegate key as credentials from root's agenix secrets.
        test-nitya-server = {
          expr =
            let
              s = cfg.systemd.services.nitya-server.serviceConfig;
            in
            {
              on = cfg.services.nitya-server.enable;
              creds = s.LoadCredential;
              tsKey = cfg.age.secrets.nityaServerTsAuthKey.rekeyFile;
              delegateKey = cfg.age.secrets.nityaDelegateKey.rekeyFile;
              owners = map (n: cfg.age.secrets.${n}.owner) [
                "nityaServerTsAuthKey"
                "nityaDelegateKey"
              ];
              # Microsoft calendars through nitya's Entra app (nitya ADR-0019)
              microsoft = lib.hasInfix "--microsoft-client-id fafa5d61-7a93-4d6d-8b0d-5adcb3c978e0" (
                builtins.unsafeDiscardStringContext s.ExecStart
              );
            };
          expected = {
            on = true;
            microsoft = true;
            creds = [
              "authkey:${cfg.age.secrets.nityaServerTsAuthKey.path}"
              "delegate-key:${cfg.age.secrets.nityaDelegateKey.path}"
              "google-client:${cfg.age.secrets.nityaGoogleClient.path}"
            ];
            tsKey = ../../secrets/anklab/leoankTsAuthKey.age;
            delegateKey = ../../secrets/ank/nityaDelegateKey.age;
            # agenix's default owner: root, by uid.
            owners = [
              "0"
              "0"
            ];
          };
        };

        # sandhi (users/ank/services/sandhi.nix, ADR-0021): ghost001 on leoank as `sandhi-ghost001`,
        # sshd published inward; its leoank key is a system secret owned by ank (no home
        # secrets here), and the user service runs with nobody logged in (linger).
        # sandhi's TUN (sandhi ADR-0010): sandhi0 owned by ank, leoank's domain routed through
        # resolved to sandhi's DNS, and the daemon told to open the device.
        test-sandhi-tun = {
          expr = {
            tun = home.services.sandhi.tun;
            owner = cfg.systemd.network.netdevs."50-sandhi0".tunConfig.User;
            inherit (cfg.systemd.network.networks."50-sandhi0") dns domains;
            resolved = cfg.services.resolved.enable;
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
          };
        };

        test-sandhi = {
          expr =
            let
              b = home.services.sandhi.backends;
              s = home.systemd.user.services.sandhi;
            in
            {
              leoank = {
                inherit (b.leoank) forwards domains;
                inherit (b.leoank.tailnet) hostname authKeyFile ephemeral;
              };
              backends = builtins.attrNames b;
              onPath = t.hasPkg "sandhi" home.home.packages;
              sshInclude = home.home.file.".ssh/config.d/sandhi".text;
              keyOwner = cfg.age.secrets.sandhiLeoankTsAuthKey.owner;
              key = cfg.age.secrets.sandhiLeoankTsAuthKey.rekeyFile;
              restart = s.Service.Restart;
              linger = cfg.users.users.ank.linger;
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
              }) (lib.range 60001 60010)
              # yajna's hub, on ghost001 only
              ++ [
                {
                  port = 7465;
                  to = "127.0.0.1:7465";
                  protocol = "tcp";
                }
              ];
              domains = [ "tail73031.ts.net" ];
              hostname = "sandhi-ghost001";
              authKeyFile = cfg.age.secrets.sandhiLeoankTsAuthKey.path;
              ephemeral = false;
            };
            backends = [
              "anklab-iroh"
              "leoank"
            ];
            onPath = true;
            sshInclude = ''
              Host *.leoank *.anklab-iroh *.tail73031.ts.net
                ProxyCommand ${lib.getExe home.services.sandhi.package} connect %h %p
            '';
            keyOwner = "ank";
            key = ../../secrets/anklab/leoankTsAuthKey.age;
            restart = "always";
            linger = true;
          };
        };

        # anklab-iroh, the iroh backend (sandhi ADR-0014): ghost001's key a system secret owned
        # by ank, homed on the relay that runs here, sandhi-iroh.leoank.me, which serves only
        # the roster's ids, with a certificate of its own.
        test-sandhi-iroh = {
          expr =
            let
              i = home.services.sandhi.backends.anklab-iroh;
              r = cfg.services.sandhi-relay;
            in
            {
              inherit (i.iroh) keyFile relay;
              members = builtins.attrNames i.iroh.peers;
              forwards = map (f: f.port) i.forwards;
              keyOwner = cfg.age.secrets.sandhiIrohKey.owner;
              key = cfg.age.secrets.sandhiIrohKey.rekeyFile;
              relayOn = r.enable;
              inherit (r) url tls openFirewall;
              allow = r.allow == builtins.attrValues i.iroh.peers;
            };
          expected = {
            keyFile = "/run/agenix/sandhiIrohKey";
            relay = "https://sandhi-iroh.leoank.me/";
            members = [
              "curiosity"
              "ghost001"
              "karkinos"
              "lgspark1"
              "lgspark3"
              "lgspark4"
              "lgspark5"
              "oppy"
              "rogue"
              "spirit"
            ];
            forwards = [ 22 ] ++ lib.range 60001 60010;
            keyOwner = "ank";
            key = ../../secrets/ank/ghost001SandhiIrohKey.age;
            relayOn = true;
            url = "https://sandhi-iroh.leoank.me/";
            tls = "letsencrypt";
            openFirewall = true;
            allow = true;
          };
        };

        test-no-failed-assertions = {
          expr = {
            system = t.failedAssertions cfg;
            home = t.failedAssertions home;
          };
          expected = {
            system = [ ];
            home = [ ];
          };
        };
      };
    };
}
