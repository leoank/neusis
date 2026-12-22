# Invariants of the real `rogue` host and `ank@rogue` home. These evaluate
# the live configurations and encode policy: stateVersions are never
# bumped with nixpkgs; the primary user, hostname, mesh/builders wiring.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      cfg = self.darwinConfigurations.rogue.config;
      home = self.homeConfigurations."ank@rogue".config;
      m = self.neusis.machines.rogue;
    in
    {
      tests.machine-rogue = {
        test-identity = {
          expr = {
            host = cfg.networking.hostName;
            computerName = cfg.networking.computerName;
            primaryUser = cfg.system.primaryUser;
            platform = self.darwinConfigurations.rogue.pkgs.stdenv.hostPlatform.system;
            homebrewUser = cfg.nix-homebrew.user;
            hostPubkey = cfg.neusis.services.secrets.hostPubkey == m.hostPubkey;
          };
          expected = {
            host = "rogue";
            computerName = "rogue";
            primaryUser = "ank";
            platform = "aarch64-darwin";
            homebrewUser = "ank";
            hostPubkey = true;
          };
        };

        # Policy: stateVersion records the release a host/home was created
        # under and is NOT bumped with nixpkgs (AGENTS.md).
        test-state-versions-are-pinned = {
          expr = {
            system = cfg.system.stateVersion;
            homeIntegrated = cfg.home-manager.users.ank.home.stateVersion;
            homeStandalone = home.home.stateVersion;
          };
          expected = {
            system = 5;
            homeIntegrated = "25.11";
            homeStandalone = "25.11";
          };
        };

        test-users-and-homes = {
          expr = {
            hmUsers = builtins.attrNames cfg.home-manager.users;
            ankShell = lib.getName cfg.users.users.ank.shell;
            ankHome = cfg.users.users.ank.home;
            standaloneUser = home.home.username;
            standaloneHome = home.home.homeDirectory;
            # the same bundles power the integrated and standalone homes
            kalam = t.hasPkg "nixvim" home.home.packages && t.hasPkg "nixvim" cfg.home-manager.users.ank.home.packages;
            neusisCli = t.hasPkg "neusis" home.home.packages;
            # comin's builds live in nom, on every machine with the neusis-cli bundle
            cominWatch = t.hasPkg "comin-watch" home.home.packages;
            yajnaConfig = home.xdg.configFile."yajna/config.toml".text;
            # yajna's zsh completion is sourced in ank's zsh
            yajnaCompletion = lib.hasInfix "yajna-zsh-completion" home.programs.zsh.initContent;
            # claude runs under `saarthi run` where the saarthi node daemon runs
            claudeUnderSaarthi = home.neusis.agent-harness.tools.claude.saarthi.enable;
          };
          expected = {
            hmUsers = [ "ank" ];
            ankShell = "zsh";
            ankHome = "/Users/ank";
            standaloneUser = "ank";
            standaloneHome = "/Users/ank";
            cominWatch = true;
            kalam = true;
            neusisCli = true;
            yajnaCompletion = true;
            claudeUnderSaarthi = true;
            yajnaConfig = ''
              default = "manthan"

              [repos]
              manthan = "/Users/ank/workspace/chaos/manthan/main"
              saarthi = "/Users/ank/workspace/repos/leoank/saarthi/main"
              sandhi = "/Users/ank/workspace/repos/leoank/sandhi/main"
              yajna = "/Users/ank/workspace/chaos/yajna/main"
            '';
          };
        };

        test-services = {
          expr = {
            linuxBuilder = cfg.nix.linux-builder.enable;
            kanata = cfg.neusis.services.kanata.enable;
            buildServer = cfg.neusis.services.build-server.enable;
            buildsOffloadTo = map (b: b.hostName) (t.seededBuilders cfg);
            # anklab_mesh: nix-darwin's tailscaled with the runxi (default), leoank
            # and shntnu profiles, in place of the Tailscale app
            tailscale = {
              inherit (cfg.neusis.services.tailscale) enable defaultProfile;
              profiles = builtins.attrNames cfg.neusis.services.tailscale.profiles;
              # the all-permission clients, ank's home secrets here only (ghost001's and
              # curiosity's tests check their absence), with the auth-key tool
              authkeyTool = t.hasPkg "neusis-ts-authkey" home.home.packages;
              routesTool = t.hasPkg "neusis-ts-routes" home.home.packages;
              devicesTool = t.hasPkg "neusis-ts-devices" home.home.packages;
              adminClients = builtins.filter (n: builtins.hasAttr n home.age.secrets) [
                "runxiTsClientId"
                "runxiTsClientSecret"
                "leoankTsClientId"
                "leoankTsClientSecret"
              ];
            };
            homebrew = cfg.homebrew.enable;
            ssh = cfg.services.openssh.enable;
          };
          expected = {
            linuxBuilder = false;
            kanata = true;
            buildServer = true;
            # spirit/oppy from the registry; the linux-builder VM is no
            # longer imported (memory)
            buildsOffloadTo = [
              "spirit"
              "oppy"
              "sandhi-lgspark1.leoank.internal"
              "sandhi-lgspark3.leoank.internal"
              "sandhi-lgspark4.leoank.internal"
              "sandhi-lgspark5.leoank.internal"
              "ghost001"
            ];
            tailscale = {
              enable = true;
              defaultProfile = "runxi";
              profiles = [
                "leoank"
                "runxi"
                "shntnu"
              ];
              authkeyTool = true;
              routesTool = true;
              devicesTool = true;
              adminClients = [
                "runxiTsClientId"
                "runxiTsClientSecret"
                "leoankTsClientId"
                "leoankTsClientSecret"
              ];
            };
            homebrew = true;
            ssh = true;
          };
        };

        # The saarthi node daemon is wired on rogue (launchd agent), pointed at
        # the ghost001 hub with its token from an agenix home secret, and the
        # `saarthi` binary is on PATH for the wrapper and ctl; the token
        # files live under ~/.config/saarthi.
        test-saarthi-node = {
          expr =
            let
              agent = home.launchd.agents.saarthi-node;
              line = lib.last agent.config.ProgramArguments;
            in
            {
              enabled = agent.enable;
              keepAlive = agent.config.KeepAlive;
              # the hub's own name on the leoank tailnet
              hub = lib.hasInfix "--hub http://saarthi-hub:7700" line;
              name = lib.hasInfix "--name rogue" line;
              # a shell from the app (saarthi ADR-0054)
              terminal = lib.hasInfix "--terminal" line;
              tokenFromSecret = lib.hasInfix "--token-file ${home.age.secrets.saarthiRogueNodeToken.path}" line;
              # its own identity on cslab, joined with ghost001's key (saarthi ADR-0048)
              tailnet = lib.hasInfix "--tailnet --tailnet-authkey-file ${home.age.secrets.saarthiNodeTailnetKey.path}" line;
              tailnetKeyPath = home.age.secrets.saarthiNodeTailnetKey.path;
              tailnetKey = home.age.secrets.saarthiNodeTailnetKey.rekeyFile;
              spawnRoot = lib.hasInfix "--spawn-root /Users/ank/workspace" line;
              profiles = lib.hasInfix "--profiles /nix/store/" line;
              sandbox =
                let
                  p = home.services.saarthi-node.profiles.sandbox;
                in
                {
                  inherit (p) backend;
                  tokenFromSecret = p.token_file == home.age.secrets.saarthiSandboxClaudeToken.path;
                  stateDir = p.state_dir;
                };
              onPath = t.hasPkg "saarthi" home.home.packages;
              tokenPath = home.age.secrets.saarthiRogueNodeToken.path;
              oldAgent = home.launchd.agents ? rc2s2-node;
              # `saarthi ctl` and `saarthi tui` find the hub and their own client token
              ctl = home.xdg.configFile."saarthi/ctl.toml".text;
            };
          expected = {
            enabled = true;
            keepAlive = true;
            hub = true;
            name = true;
            terminal = true;
            tokenFromSecret = true;
            tailnet = true;
            tailnetKeyPath = "/Users/ank/.config/saarthi/tailnet-authkey";
            tailnetKey = ../../secrets/anklab/leoankTsAuthKey.age;
            spawnRoot = true;
            profiles = true;
            sandbox = {
              backend = "seatbelt";
              tokenFromSecret = true;
              stateDir = "~/.local/state/saarthi/sandbox";
            };
            onPath = true;
            tokenPath = "/Users/ank/.config/saarthi/node-token";
            oldAgent = false;
            # ctl reaches the hub through saarthi's own leoank identity (saarthi ADR-0085);
            # `hub` is for --direct
            ctl = ''
              tailnet_hub = "http://saarthi-hub:7700"
              tailnet_authkey_file = "/Users/ank/.config/saarthi/tailnet-authkey"
              hub = "http://ghost001:7700"
              token_file = "/Users/ank/.config/saarthi/client-token"
            '';
          };
        };

        # ADR-0022, ADR-0033, EXP-20261207-spatnj: the node runs saarthi-node from a copy signed
        # as dev.leoank.saarthi with ank's key, made by his home's signing job, which signs the
        # current build and reloads the node, so the Local Network grant survives updates;
        # `saarthi`, the client, runs as built (saarthi ADR-0083).
        test-saarthi-node-runs-a-signed-copy =
          let
            copy = "/Users/ank/Library/Application Support/neusis/signed/dev.leoank.saarthi/saarthi-node";
            upstream = "${self.inputs.saarthi.packages.aarch64-darwin.saarthi}/bin/saarthi-node";
            pkg = home.services.saarthi-node.package;
            # the node's script, read without building it
            wrapper = pkg.nodeScript.drvAttrs.text;
            registered = home.neusis.signing.programs.saarthi-node;
          in
          {
            expr = {
              mainProgram = pkg.meta.mainProgram;
              # the copy first, the store build until the job has made it
              execsCopy = lib.hasInfix "copy=${lib.escapeShellArg copy}" wrapper && lib.hasInfix ''exec "$copy"'' wrapper;
              fallsBack = lib.hasInfix "exec ${builtins.unsafeDiscardStringContext upstream} " wrapper;
              # the node and the shell holder start through this package
              nodeRunsIt = lib.hasInfix (builtins.unsafeDiscardStringContext "${pkg}/bin/saarthi-node") (
                builtins.unsafeDiscardStringContext (lib.last home.launchd.agents.saarthi-node.config.ProgramArguments)
              );
              signsUpstream = builtins.unsafeDiscardStringContext registered.program == upstream;
              inherit (registered) identifier path restart;
            };
            expected = {
              mainProgram = "saarthi";
              execsCopy = true;
              fallsBack = true;
              nodeRunsIt = true;
              signsUpstream = true;
              identifier = "dev.leoank.saarthi";
              path = copy;
              restart = [ "org.nix-community.home.saarthi-node" ];
            };
          };

        # sandhi's agent, and ssh's ProxyCommand, run a copy signed as dev.leoank.sandhi, so its
        # Local Network grant survives sandhi updates (ADR-0033): before, every sandhi change
        # asked again.
        test-sandhi-runs-a-signed-copy =
          let
            copy = "/Users/ank/Library/Application Support/neusis/signed/dev.leoank.sandhi/sandhi";
            upstream = lib.getExe self.inputs.sandhi.packages.aarch64-darwin.sandhi;
            pkg = home.services.sandhi.package;
            registered = home.neusis.signing.programs.sandhi;
          in
          {
            expr = {
              agentRunsIt = lib.hasInfix (builtins.unsafeDiscardStringContext "${pkg}/bin/sandhi ") (
                builtins.unsafeDiscardStringContext (lib.concatStringsSep " " home.launchd.agents.sandhi.config.ProgramArguments)
              );
              launcher = pkg == registered.launcher;
              signsUpstream = builtins.unsafeDiscardStringContext registered.program == builtins.unsafeDiscardStringContext upstream;
              inherit (registered) identifier path restart;
            };
            expected = {
              agentRunsIt = true;
              launcher = true;
              signsUpstream = true;
              identifier = "dev.leoank.sandhi";
              path = copy;
              restart = [ "org.nix-community.home.sandhi" ];
            };
          };

        # One signing job per scope (ADR-0033): the system's, with the root-only key, signs
        # kanata and comin; ank's, with his key, signs his services' programs. The per-program
        # jobs are gone, and the copies stay where they were, so no grant is asked again.
        test-one-signing-job-per-scope = {
          expr = {
            system = builtins.attrNames cfg.neusis.signing.programs;
            systemKey = cfg.neusis.signing.keyFile;
            systemJobs = lib.filter (lib.hasInfix "sign") (builtins.attrNames cfg.launchd.daemons);
            systemLabel = cfg.launchd.daemons.neusis-sign.serviceConfig.Label;
            home = builtins.attrNames home.neusis.signing.programs;
            homeKey = home.neusis.signing.keyFile;
            homeKeyFile = home.age.secrets.neusisCodesignAnk.rekeyFile;
            homeJobs = lib.filter (lib.hasInfix "sign") (builtins.attrNames home.launchd.agents);
            paths = lib.mapAttrsToList (_: p: p.path) (cfg.neusis.signing.programs // home.neusis.signing.programs);
          };
          expected = {
            system = [
              "comin"
              "kanata"
            ];
            systemKey = "/run/agenix/neusisCodesignSystem";
            systemJobs = [ "neusis-sign" ];
            systemLabel = "org.neusis.sign";
            home = [
              "deskflow-core"
              "saarthi-node"
              "sandhi"
            ];
            homeKey = "/Users/ank/.config/neusis/codesign-ank.pem";
            homeKeyFile = ../../secrets/ank/neusisCodesignAnk.age;
            homeJobs = [ "neusis-sign" ];
            paths = [
              "/Library/Application Support/neusis/signed/dev.leoank.comin/comin"
              "/Users/ank/Library/Application Support/neusis/signed/dev.leoank.deskflow/deskflow-core"
              "/Library/Application Support/neusis/signed/dev.leoank.kanata/kanata"
              "/Users/ank/Library/Application Support/neusis/signed/dev.leoank.saarthi/saarthi-node"
              "/Users/ank/Library/Application Support/neusis/signed/dev.leoank.sandhi/sandhi"
            ];
          };
        };

        # gclb-sync clones ank's own repos side by side under ~/workspace/repos/leoank.
        test-bootstrap-repos-clone-ank-projects = {
          expr = map (r: r.dest or null) home.neusis.supercharged-git.tools.bootstrap-repos.repos;
          expected = [
            "leoank/neusis"
            "leoank/yajna"
            "leoank/saarthi"
            "leoank/manthan"
            "leoank/anvesana"
            null
          ];
        };

        # OpenCode 2 reads its theme from cli.json; stylix still writes OpenCode 1's tui.json.
        # The claude wrapper has claude's version, by which home-manager loads its plugins.
        # home-manager warns about either.
        test-agents-config-without-warnings = {
          expr = {
            inherit (home.programs.opencode) tui;
            theme = home.programs.opencode.cli.theme.name;
            claudeVersioned = lib.getVersion home.programs.claude-code.package != "";
            warnings = home.warnings;
          };
          expected = {
            tui = { };
            theme = "stylix";
            claudeVersioned = true;
            warnings = [ ];
          };
        };

        # binds.conf is aerc's vendored default plus ank's keys: aerc reads no defaults once
        # the file exists. A new aerc fails `version` until users/ank/mail/aerc-binds.conf is
        # refreshed from its share/aerc/binds.conf.
        test-aerc-binds-keep-the-defaults = {
          expr =
            let
              binds = home.programs.aerc.extraBinds;
            in
            {
              version = home.programs.aerc.package.version;
              defaults = lib.all (l: lib.hasInfix l binds) [
                "[messages]"
                "[compose]"
                "q = :close<Enter>"
                "| = :pipe<space>"
              ];
              # <C-r>: sync the selected account now, through its own mbsync channel
              syncKey = lib.hasInfix "[messages]\n# ank: sync the selected account now" binds
                && lib.hasInfix "<C-r> = :check-mail<Enter>" binds;
              syncCmd = lib.mapAttrs (
                name: a:
                let
                  x = a.aerc.extraAccounts;
                in
                lib.hasInfix "/bin/mbsync ${name}; s=$?; " x.check-mail-cmd
                && lib.hasSuffix "/bin/notmuch new; exit $s" x.check-mail-cmd
                && x.check-mail-timeout == "5m"
                && !(x ? check-mail)
              ) home.accounts.email.accounts;
              nvimView = lib.hasInfix "[view]\n# ank: open the current part in nvim" binds
                && lib.hasInfix "<C-e> = :pipe -s -p nvim -R '+setlocal ft=mail nomodified' -<Enter>" binds;
            };
          expected = {
            version = "0.22.1";
            defaults = true;
            nvimView = true;
            syncKey = true;
            syncCmd = {
              cam = true;
              gmail = true;
              leoank = true;
              mrclmb = true;
            };
          };
        };

        # Mail (ADR-0019): four accounts synced by mbsync, indexed by notmuch,
        # read in aerc. Passwords come from agenix secrets at stable paths;
        # the Microsoft 365 account signs in with an oama access token.
        test-mail = {
          expr =
            let
              accounts = home.accounts.email.accounts;
              on = a: a.mbsync.enable && a.notmuch.enable && a.aerc.enable;
            in
            {
              accounts = lib.mapAttrs (_: a: {
                inherit (a) address;
                synced = on a;
              }) accounts;
              primary = lib.attrNames (lib.filterAttrs (_: a: a.primary) accounts);
              passwords = lib.mapAttrs (_: a: {
                cat = lib.hasSuffix "/bin/cat" (lib.head a.passwordCommand);
                file = lib.last a.passwordCommand;
              }) (lib.filterAttrs (n: _: n != "cam") accounts);
              camToken = lib.hasSuffix "/bin/oama access ak2396@cam.ac.uk" (
                lib.concatStringsSep " " accounts.cam.passwordCommand
              );
              camAuth = {
                mbsync = accounts.cam.mbsync.extraConfig.account.AuthMechs;
                inherit (accounts.cam.aerc) imapAuth smtpAuth;
              };
              sync = home.launchd.agents.mail-sync.enable;
              # The XOAUTH2 plugin is visible to every account; the password
              # accounts must not offer their password as a bearer token.
              authMechs = lib.mapAttrs (_: a: a.mbsync.extraConfig.account.AuthMechs or null) accounts;
              # mbsync's errors can quote the sign-in exchange: never /tmp.
              logDir = home.neusis.services.mail-sync.logDir;
              # aerc shows no body without filters (HM's aerc.conf replaces aerc's own).
              bodyFilter = home.programs.aerc.extraConfig.filters."text/plain";
              # Code attachments by file name, ahead of text/plain (first match
              # wins, keys are sorted): bat, without paging.
              codeFilter =
                let
                  f = home.programs.aerc.extraConfig.filters;
                  key = lib.findFirst (lib.hasPrefix ".filename,~") null (lib.attrNames f);
                in
                {
                  beforePlain = key != null && key < "text/plain";
                  py = key != null && builtins.match ".*[|(]py[|)].*" key != null;
                  bat = key != null && lib.hasInfix "/bin/bat -fP" f.${key};
                };
              # oama sets the keychain item's access list only on create, so a
              # token refresh doesn't ask for the keychain password.
              oamaPatched = lib.any (pa: lib.hasSuffix "oama-keychain-update.patch" (toString pa)) (
                lib.head (lib.filter (pk: (pk.pname or "") == "oama") home.home.packages)
              ).patches;
            };
          expected = {
            accounts = {
              leoank = {
                address = "ank@leoank.me";
                synced = true;
              };
              gmail = {
                address = "leoank98@gmail.com";
                synced = true;
              };
              mrclmb = {
                address = "kumar@mrclmb.ac.uk";
                synced = true;
              };
              cam = {
                address = "ak2396@cam.ac.uk";
                synced = true;
              };
            };
            primary = [ "leoank" ];
            passwords = {
              leoank = {
                cat = true;
                file = "/Users/ank/.config/mail/mailMigadu";
              };
              gmail = {
                cat = true;
                file = "/Users/ank/.config/mail/mailGmail";
              };
              mrclmb = {
                cat = true;
                file = "/Users/ank/.config/mail/mailMrclmb";
              };
            };
            camToken = true;
            camAuth = {
              mbsync = "XOAUTH2";
              imapAuth = "xoauth2";
              smtpAuth = "xoauth2";
            };
            sync = true;
            authMechs = {
              leoank = "PLAIN";
              gmail = "PLAIN";
              mrclmb = "PLAIN";
              cam = "XOAUTH2";
            };
            logDir = "/Users/ank/Library/Logs";
            bodyFilter = "colorize";
            codeFilter = {
              beforePlain = true;
              py = true;
              bat = true;
            };
            oamaPatched = true;
          };
        };

        # Enrolled in auto-updates as the canary: comin polls this repo's
        # deploy/canary every minute, trusts only the registry signers and
        # emails failures through the notify secret.
        test-auto-update = {
          expr = {
            inherit (cfg.services.comin) enable;
            remotes = map (r: {
              inherit (r) url;
              branch = r.branches.main.name;
              period = r.poller.period;
            }) cfg.services.comin.remotes;
            signers =
              cfg.services.comin.sshAllowedSignersPath != null
              && cfg.neusis.services.auto-update.signers == self.neusis.registry.signers.anklab;
            notify = cfg.neusis.services.auto-update.notify.environmentFile;
            emailTo = cfg.neusis.services.auto-update.notify.emailTo;
            # comin's daemon has no App Management permission (2026-11-01).
            appManagementCheck = cfg.home-manager.users.ank.targets.darwin.copyApps.enableChecks;
            # so comin runs a signed copy, granted App Management once, that survives its
            # rebuilds (ADR-0022, EXP-20261209-0daxns)
            cominSigned = cfg.neusis.services.auto-update.darwin.signing.enable && cfg.neusis.signing.programs ? comin;
            cominSignKey = cfg.neusis.signing.keyFile;
          };
          expected = {
            enable = true;
            remotes = [
              {
                url = "https://github.com/leoank/neusis.git";
                branch = "deploy/canary";
                period = 60;
              }
            ];
            signers = true;
            notify = "/run/agenix/autoUpdateNotify";
            emailTo = [ "leoank98@gmail.com" ];
            appManagementCheck = false;
            cominSigned = true;
            cominSignKey = "/run/agenix/neusisCodesignSystem";
          };
        };

        # yajna's node (yajna ADR-0049): every notebook, always on, linked to the hub on ghost001
        # (ADR-0050) over sandhi's TUN with its token, a home secret at a fixed path for
        # launchd; the browser's client token beside it
        test-yajna-node = {
          expr =
            let
              a = home.launchd.agents.yajna-node;
            in
            {
              inherit (a) enable;
              args = lib.drop 1 a.config.ProgramArguments;
              keepAlive = a.config.KeepAlive;
              gitOnPath = lib.hasInfix "-git-" a.config.EnvironmentVariables.PATH;
              clientToken = home.age.secrets.yajnaRogueHubClientToken.path;
            };
          expected = {
            enable = true;
            args = [
              "node"
              "run"
              "--port"
              "7464"
              "--hub"
              "http://sandhi-ghost001.tail73031.ts.net:7465"
              "--hub-token-file"
              "/Users/ank/.config/yajna/hub-token"
            ];
            keepAlive = true;
            gitOnPath = true;
            clientToken = "/Users/ank/.config/yajna/hub-client-token";
          };
        };

        # cargo-sweep trims ~/workspace's target/ dirs daily (rogue's disk filled, 2026-11-27).
        test-cargo-sweep = {
          expr =
            let
              a = home.launchd.agents.cargo-sweep;
            in
            {
              inherit (a) enable;
              args = lib.drop 1 a.config.ProgramArguments;
              daily = map (i: { inherit (i) Hour Minute; }) a.config.StartCalendarInterval;
              cargoOnPath = lib.hasInfix "-cargo-" a.config.EnvironmentVariables.PATH;
            };
          expected = {
            enable = true;
            args = [
              "sweep"
              "--recursive"
              "--time"
              "14"
              "/Users/ank/workspace"
            ];
            daily = [
              {
                Hour = 13;
                Minute = 0;
              }
            ];
            cargoOnPath = true;
          };
        };

        # kanata runs the copy signed with the root-only system key (ADR-0022, ADR-0033), so
        # Input Monitoring survives kanata rebuilds.
        test-kanata-runs-signed-copy = {
          expr = {
            inherit (cfg.neusis.services.kanata.darwin.signing) enable identifier;
            inherit (cfg.neusis.signing) keyFile;
            cert = baseNameOf (toString cfg.neusis.signing.certFile);
            keyOwner = cfg.age.secrets.neusisCodesignSystem.owner;
            keyMode = cfg.age.secrets.neusisCodesignSystem.mode;
            runs = builtins.head cfg.launchd.daemons.kanata-default.serviceConfig.ProgramArguments;
            signJob = cfg.neusis.signing.programs ? kanata && cfg.launchd.daemons ? neusis-sign;
          };
          expected = {
            enable = true;
            identifier = "dev.leoank.kanata";
            keyFile = "/run/agenix/neusisCodesignSystem";
            cert = "neusisCodesignSystem.crt";
            keyOwner = "0";
            keyMode = "0400";
            runs = "/Library/Application Support/neusis/signed/dev.leoank.kanata/kanata";
            signJob = true;
          };
        };

        # nitya's node (users/ank/services/nitya.nix, nitya ADR-0016): `nitya-node` on PATH with
        # rogue's settings, the leoank key at a fixed path, the hourly audit check.
        test-nitya-node = {
          expr =
            let
              n = home.services.nitya-node;
              a = home.launchd.agents.nitya-node-audit;
            in
            {
              inherit (n) enable hostname server authKeyFile stateDir;
              key = home.age.secrets.nityaNodeTsAuthKey.rekeyFile;
              onPath = t.hasPkg "nitya-node" home.home.packages;
              check = lib.drop 1 a.config.ProgramArguments;
              every = a.config.StartInterval;
            };
          expected = {
            enable = true;
            hostname = "nitya-node-rogue";
            server = "nitya:7300";
            authKeyFile = "/Users/ank/.config/nitya/leoank-authkey";
            stateDir = "/Users/ank/.local/state/nitya-node";
            key = ../../secrets/anklab/leoankTsAuthKey.age;
            onPath = true;
            check = [
              "audit"
              "verify"
            ];
            every = 3600;
          };
        };

        # sandhi (users/ank/services/sandhi.nix, ADR-0021): rogue on leoank as `sandhi-rogue`
        # whatever its system tailnet, sshd published inward, `*.leoank` through
        # `sandhi connect` in ~/.ssh/config.d/sandhi, which rogue's hand-written
        # ~/.ssh/config includes by hand (home-manager does not manage it here).
        # sandhi's TUN (sandhi ADR-0010): the root helper as a launchd daemon for ank, with
        # leoank's domain, and the daemon told to ask it for a utun.
        test-sandhi-tun = {
          expr = {
            tun = home.services.sandhi.tun;
            helper = builtins.tail cfg.launchd.daemons.sandhi-helper.serviceConfig.ProgramArguments;
            # mosh through sandhi (sandhi EXP-20261211-c4ywwn)
            mosh = home.home.shellAliases.mosh;
            moshInstalled = t.hasPkg "mosh" home.home.packages;
          };
          expected = {
            tun = {
              device = null;
              helper = "/var/run/sandhi-helper.sock";
            };
            helper = [
              "--user"
              "ank"
              "--dns-port"
              "53053"
              "--socket"
              "/var/run/sandhi-helper.sock"
              "--domain"
              "tail73031.ts.net"
              "--domain"
              "leoank.internal"
              "--domain"
              "runxi.internal"
              "--domain"
              "anklab-iroh.internal"
            ];
            mosh = "mosh -p 60001:60010 --experimental-remote-ip=local";
            moshInstalled = true;
          };
        };

        test-sandhi = {
          expr =
            let
              b = home.services.sandhi.backends;
              agent = home.launchd.agents.sandhi;
            in
            {
              leoank = {
                inherit (b.leoank) forwards domains;
                inherit (b.leoank.tailnet) hostname authKeyFile ephemeral;
              };
              runxi = {
                inherit (b.runxi) forwards domains;
                inherit (b.runxi.tailnet) hostname authKeyFile;
              };
              runxiKey = home.age.secrets.sandhiRunxiTsAuthKey.rekeyFile;
              # anklab-iroh, the iroh backend: its key a home secret of rogue's own
              iroh = {
                inherit (b.anklab-iroh.iroh) keyFile relay;
                members = builtins.attrNames b.anklab-iroh.iroh.peers;
              };
              irohKey = home.age.secrets.sandhiIrohKey.rekeyFile;
              backends = builtins.attrNames b;
              onPath = t.hasPkg "sandhi" home.home.packages;
              sshInclude = home.home.file.".ssh/config.d/sandhi".text;
              keyPath = home.age.secrets.sandhiLeoankTsAuthKey.path;
              key = home.age.secrets.sandhiLeoankTsAuthKey.rekeyFile;
              agent = agent.enable && agent.config.KeepAlive;
              sshManaged = home.programs.ssh.enable;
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
              hostname = "sandhi-rogue";
              authKeyFile = "/Users/ank/.config/sandhi/leoank-authkey";
              ephemeral = false;
            };
            # runxi too, sandhi's view of the system tailnet: nothing published, no domains
            runxi = {
              forwards = [ ];
              domains = [ ];
              hostname = "sandhi-rogue";
              authKeyFile = "/Users/ank/.config/sandhi/runxi-authkey";
            };
            runxiKey = ../../secrets/anklab/runxiTsAuthKey.age;
            iroh = {
              keyFile = "/Users/ank/.config/sandhi/iroh-key";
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
            };
            irohKey = ../../secrets/ank/rogueSandhiIrohKey.age;
            backends = [
              "anklab-iroh"
              "leoank"
              "runxi"
            ];
            onPath = true;
            sshInclude = ''
              Host *.leoank *.anklab-iroh *.tail73031.ts.net
                ProxyCommand ${lib.getExe home.services.sandhi.package} connect %h %p
            '';
            keyPath = "/Users/ank/.config/sandhi/leoank-authkey";
            key = ../../secrets/anklab/leoankTsAuthKey.age;
            agent = true;
            sshManaged = false;
          };
        };

        # The OCI CLI's credentials are files at ~/.oci with the secret's mode, not symlinks
        # (it checks with lstat and warns on a symlink's 0755).
        # GNOME-only stylix files stay off darwin: a sourceless xdg.dataFile entry (the shell
        # theme's onChange hook, guarded below the entry) failed rogue's whole evaluation.
        test-no-gnome-shell-theme-file = {
          expr = {
            integrated = cfg.home-manager.users.ank.xdg.dataFile ? "themes/Stylix/gnome-shell/gnome-shell.css";
            standalone = home.xdg.dataFile ? "themes/Stylix/gnome-shell/gnome-shell.css";
          };
          expected = {
            integrated = false;
            standalone = false;
          };
        };

        # The lab's Ceph share is mounted by hand (`smb-lmb-cephfs mount|umount`), not kept
        # mounted by an agent: a kept mount raised a notification on every network change.
        test-lmb-cephfs-on-demand = {
          expr = {
            inherit (cfg.neusis.services.smb-mount.mounts.lmb-cephfs) onDemand mountPoint;
            agent = cfg.launchd.user.agents ? neusis-smb-mount-lmb-cephfs;
            onPath = t.hasPkg "smb-lmb-cephfs" cfg.environment.systemPackages;
          };
          expected = {
            onDemand = true;
            mountPoint = "/Volumes/lmb/cephfs";
            agent = false;
            onPath = true;
          };
        };

        # cephfs2 likewise, its own share on its own gateway (EXP-20261221-dh6e6d)
        test-lmb-cephfs2-on-demand = {
          expr = {
            inherit (cfg.neusis.services.smb-mount.mounts.lmb-cephfs2) onDemand mountPoint url;
            agent = cfg.launchd.user.agents ? neusis-smb-mount-lmb-cephfs2;
            onPath = t.hasPkg "smb-lmb-cephfs2" cfg.environment.systemPackages;
          };
          expected = {
            onDemand = true;
            mountPoint = "/Volumes/lmb/cephfs2";
            url = "//cephfs2.lmb.internal/cephfs2/kumar";
            agent = false;
            onPath = true;
          };
        };

        # teraraid3 likewise, through the NFS server's SMB (EXP-20261221-dh6e6d)
        test-lmb-teraraid-on-demand = {
          expr = {
            inherit (cfg.neusis.services.smb-mount.mounts.lmb-teraraid) onDemand mountPoint url;
            agent = cfg.launchd.user.agents ? neusis-smb-mount-lmb-teraraid;
            onPath = t.hasPkg "smb-lmb-teraraid" cfg.environment.systemPackages;
          };
          expected = {
            onDemand = true;
            mountPoint = "/Volumes/lmb/teraraid";
            url = "//nfs1.lmb.internal/teraraid3/kumar";
            agent = false;
            onPath = true;
          };
        };

        # Istore's science area likewise (EXP-20261221-dh6e6d)
        test-lmb-istore-on-demand = {
          expr = {
            inherit (cfg.neusis.services.smb-mount.mounts.lmb-istore) onDemand mountPoint url;
            agent = cfg.launchd.user.agents ? neusis-smb-mount-lmb-istore;
            onPath = t.hasPkg "smb-lmb-istore" cfg.environment.systemPackages;
          };
          expected = {
            onDemand = true;
            mountPoint = "/Volumes/lmb/istore";
            url = "//istore.lmb.internal/science-data-home";
            agent = false;
            onPath = true;
          };
        };

        # the atg jump for hex/hal/max, one shared connection per login
        test-lmb-atg-ssh = {
          expr =
            let
              text = home.home.file.".ssh/config.d/lmb-atg".text;
            in
            {
              atg = lib.hasInfix "HostName atg.mrc-lmb.cam.ac.uk" text;
              shared = lib.hasInfix "ControlMaster auto" text;
              jumps = map (h: lib.hasInfix "Host ${h}-atg\n  HostName ${h}\n  User kumar\n  ProxyJump atg" text) [
                "hex"
                "hal"
                "max"
              ];
            };
          expected = {
            atg = true;
            shared = true;
            jumps = [
              true
              true
              true
            ];
          };
        };

        # globus-cli for transfers through the lab's Globus endpoint, in both homes
        test-globus-cli-in-ank-home = {
          expr = {
            standalone = t.hasPkg "globus-cli" home.home.packages;
            integrated = t.hasPkg "globus-cli" cfg.home-manager.users.ank.home.packages;
          };
          expected = {
            standalone = true;
            integrated = true;
          };
        };

        test-oci-credentials-are-files = {
          expr = map (n: {
            inherit (home.age.secrets.${n}) path symlink mode;
          }) [ "ociApiKey" "ociConfig" ];
          expected = [
            {
              path = "/Users/ank/.oci/neusis_api_key.pem";
              symlink = false;
              mode = "0400";
            }
            {
              path = "/Users/ank/.oci/config";
              symlink = false;
              mode = "0400";
            }
          ];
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
