# Invariants of the LMB sparks (machines/lgspark.nix): home-only machines with ank's home as
# kumar behind a swapped $HOME in proot (ADR-0028), and home secrets limited to gh and atuin,
# saarthi's node token and the leoank key, each spark with its own user key; sandhi without a
# TUN, its state on the spark's own disk.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      sparks = [
        "lgspark1"
        "lgspark3"
        "lgspark4"
        "lgspark5"
      ];
      home = name: self.homeConfigurations."ank@${name}".config;
      h4 = home "lgspark4";
    in
    {
      tests.machine-lgspark = {
        # A home each, and no system.
        test-homes-only = {
          expr = {
            homes = lib.filter (lib.hasInfix "@lgspark") (builtins.attrNames self.homeConfigurations);
            systems = lib.filter (n: lib.hasPrefix "lgspark" n) (
              builtins.attrNames self.nixosConfigurations ++ builtins.attrNames self.darwinConfigurations
            );
            platform = map (n: self.neusis.machines.${n}.system) sparks;
          };
          expected = {
            homes = map (n: "ank@${n}") sparks;
            systems = [ ];
            platform = map (_: "aarch64-linux") sparks;
          };
        };

        # kumar on the shared NFS home, behind the swap, the lab cache's key bound back in.
        test-home-behind-the-swap = {
          expr = {
            user = h4.home.username;
            dir = h4.home.homeDirectory;
            proot = {
              inherit (h4.neusis.proot-home)
                enable
                host
                configName
                bindBack
                ;
            };
            cacheFirst = lib.hasInfix "substituters = file:///net/flash/flash/kumar/nix-cache " h4.neusis.proot-home.nixConfig;
            failed = t.failedAssertions h4;
          };
          expected = {
            user = "kumar";
            dir = "/lmb/home/kumar";
            proot = {
              enable = true;
              host = "lgspark4";
              configName = "ank@lgspark4";
              bindBack = [
                ".ssh"
                ".config/nix"
              ];
            };
            cacheFirst = true;
            failed = [ ];
          };
        };

        # `quota` on every spark: home and Ceph usage through the lab's tools, getfattr from nixpkgs
        test-quota-on-every-spark = {
          expr = map (n: {
            pkg = t.hasPkg "lmb-quota" (home n).home.packages;
            alias = (home n).home.shellAliases.quota or null;
          }) sparks;
          expected = map (_: {
            pkg = true;
            alias = "lmb-quota";
          }) sparks;
        };

        # Cron keeps each spark's services up and follows canary signed (EXP-20261209-jygrnc):
        # the secrets live on /ssd, not under /run/user, which needs a login session; the
        # launcher restarts the services when agenix's mount script (any secret) changes.
        test-tick-follows-canary = {
          expr = map (
            name:
            let
              c = home name;
              p = c.neusis.proot-home;
              l = p.launcherText;
            in
            {
              inherit (p.tick) schedule;
              buildServer = p.buildServer.enable;
              inherit (p.autoUpdate) branch testingBranch;
              signers = map (x: x.principal) p.autoUpdate.signers;
              secretsDir = c.age.secretsDir;
              noSession = lib.hasInfix "[ -z \"\" ] || [ -n \"\${XDG_RUNTIME_DIR-}\" ] || exit 0" l;
              mountChecked = lib.hasInfix "[ ! -e \"/ssd/kumar/.neusis/agenix\" ]" l;
              restartsOnSecrets = lib.hasInfix (builtins.unsafeDiscardStringContext "SM=${toString (lib.toList c.systemd.user.services.agenix.Service.ExecStart)}\n") l;
              nodeToken = lib.hasPrefix "/ssd/kumar/.neusis/agenix/" c.age.secrets."saarthi${lib.toUpper (lib.substring 0 1 name)}${lib.substring 1 (-1) name}NodeToken".path;
            }
          ) sparks;
          expected = map (name: {
            schedule = "* * * * *";
            buildServer = true;
            branch = "deploy/canary";
            testingBranch = "testing-${name}";
            signers = map (x: x.principal) self.neusis.registry.signers.anklab;
            secretsDir = "/ssd/kumar/.neusis/agenix";
            noSession = true;
            mountChecked = true;
            restartsOnSecrets = true;
            nodeToken = true;
          }) sparks;
        };

        # Only gh (with its login) and atuin, decrypted with each spark's own key (the host keys are root-only)
        # and rekeyed apart from the other homes.
        test-secrets-per-spark-key = {
          expr = map (
            name:
            let
              c = home name;
            in
            {
              secrets = builtins.attrNames c.age.secrets;
              ids = c.age.identityPaths;
              key = c.age.rekey.hostPubkey == lib.fileContents ../../secrets/ank/${name}UserKey.pub;
              dir = lib.hasSuffix "/secrets/rekeyed/hm/ank-${name}" (toString c.age.rekey.localStorageDir);
              # gh logs in with the token secret (hmBundles.gh-token-login)
              ghLogin = lib.hasInfix c.age.secrets.ghauthToken.path c.programs.gh.package.drvAttrs.buildCommand;
            }
          ) sparks;
          expected = map (name: {
            secrets = [
              "atuinKey"
              "atuinSession"
              "ghauthToken"
            ]
            ++ lib.optional (name == "lgspark1") "saarthiLgspark1ClientToken"
            ++ [
              "saarthiLgspark${lib.removePrefix "lgspark" name}NodeToken"
              "saarthiNodeTailnetKey"
              "sandhiIrohKey"
              "sandhiLeoankTsAuthKey"
            ];
            ids = [ "/ssd/kumar/.neusis/id_ed25519" ];
            key = true;
            dir = true;
            ghLogin = true;
          }) sparks;
        };

        # saarthi's node on every spark: it and its shell holder under dinit, with the spark's
        # own node token. `saarthi ctl` only on lgspark1 (a client token at a path ctl reads as
        # written); the others have no client token and no ctl config. sandhi under dinit beside
        # it (test-sandhi-on-every-spark).
        test-saarthi-on-every-spark = {
          expr = map (
            name:
            let
              c = home name;
              N = lib.removePrefix "lgspark" name;
            in
            {
              node = {
                inherit (c.services.saarthi-node) enable name hub;
                token = c.services.saarthi-node.tokenFile == c.age.secrets."saarthiLgspark${N}NodeToken".path;
              };
              dinit = builtins.attrNames c.neusis.proot-home.dinitServices;
              ctl = c.xdg.configFile ? "saarthi/ctl.toml";
              ctlToken =
                c.xdg.configFile ? "saarthi/ctl.toml"
                &&
                  lib.hasInfix ''token_file = "/lmb/home/kumar/.config/saarthi/client-token"''
                    c.xdg.configFile."saarthi/ctl.toml".text;
              failed = t.failedAssertions c;
            }
          ) sparks;
          expected = map (name: {
            node = {
              enable = true;
              inherit name;
              hub = "http://saarthi-hub:7700";
              token = true;
            };
            dinit = [
              "boot"
              "saarthi-node"
              "saarthi-shells"
              "sandhi"
            ];
            ctl = name == "lgspark1";
            ctlToken = name == "lgspark1";
            failed = [ ];
          }) sparks;
        };

        # sandhi on every spark (users/ank/services/sandhi.nix): `sandhi-<spark>` on leoank and
        # `<spark>` on anklab-iroh with the spark's sshd published, no TUN (no root), state and socket on /ssd, not the NFS
        # home; no ssh include, since ~/.ssh is the real one every LMB machine shares.
        test-sandhi-on-every-spark = {
          expr = map (
            name:
            let
              c = home name;
              b = c.services.sandhi.backends.leoank;
              i = c.services.sandhi.backends.anklab-iroh;
            in
            {
              inherit (c.services.sandhi) enable stateDir socket tun;
              # and anklab-iroh, its key a home secret of the spark's own, linked into the home
              # when the launcher mounts the secrets
              iroh = {
                inherit (i.iroh) relay;
                key = i.iroh.keyFile == c.age.secrets.sandhiIrohKey.path;
                forwards = i.forwards == b.forwards;
              };
              inherit (b) forwards;
              inherit (b.tailnet) hostname ephemeral;
              key = b.tailnet.authKeyFile == c.age.secrets.sandhiLeoankTsAuthKey.path;
              sshInclude = c.home.file ? ".ssh/config.d/sandhi";
              # no mosh: ssh runs mosh-server outside the proot home
              moshAlias = c.home.shellAliases ? mosh;
              dinit = c.neusis.proot-home.dinitServices ? sandhi;
            }
          ) sparks;
          expected = map (name: {
            enable = true;
            stateDir = "/ssd/kumar/.neusis/sandhi";
            socket = "/ssd/kumar/.neusis/sandhi.sock";
            tun = null;
            iroh = {
              relay = "https://sandhi-iroh.leoank.me/";
              key = true;
              forwards = true;
            };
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
            hostname = "sandhi-${name}";
            ephemeral = false;
            key = true;
            sshInclude = false;
            moshAlias = false;
            dinit = true;
          }) sparks;
        };
      };
    };
}
