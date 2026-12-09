# Invariants of the LMB sparks (machines/lgspark.nix): home-only machines with ank's home as
# kumar behind a swapped $HOME in proot (ADR-0028), and home secrets limited to gh and atuin,
# and saarthi's node token on each, each spark with its own user key.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      sparks = [
        "lgspark1"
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
            platform = [
              "aarch64-linux"
              "aarch64-linux"
              "aarch64-linux"
            ];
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
            ];
            ids = [ "/ssd/kumar/.neusis/id_ed25519" ];
            key = true;
            dir = true;
            ghLogin = true;
          }) sparks;
        };

        # saarthi's node on every spark: it and its shell holder under dinit, with the spark's
        # own node token. `saarthi ctl` only on lgspark1 (a client token at a path ctl reads as
        # written); the others have no client token and no ctl config. No sandhi on any (it
        # needs systemd).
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
              sandhi = c.services.sandhi.enable or false;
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
            ];
            ctl = name == "lgspark1";
            ctlToken = name == "lgspark1";
            sandhi = false;
            failed = [ ];
          }) sparks;
        };
      };
    };
}
