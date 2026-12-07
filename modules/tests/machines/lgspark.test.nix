# Invariants of the LMB sparks (machines/lgspark.nix): home-only machines with ank's home as
# kumar behind a swapped $HOME in proot (ADR-0028), and home secrets limited to gh and atuin,
# each spark with its own user key.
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

        # Only gh and atuin, decrypted with each spark's own key (the host keys are root-only)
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
            }
          ) sparks;
          expected = map (_: {
            secrets = [
              "atuinKey"
              "atuinSession"
              "ghauthToken"
            ];
            ids = [ "/ssd/kumar/.neusis/id_ed25519" ];
            key = true;
            dir = true;
          }) sparks;
        };

        # No daemons that need systemd (proot has none).
        test-no-daemons = {
          expr = {
            saarthi = h4.services.saarthi-node.enable or false;
            sandhi = h4.services.sandhi.enable or false;
          };
          expected = {
            saarthi = false;
            sandhi = false;
          };
        };
      };
    };
}
