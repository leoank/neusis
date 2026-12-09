# Invariants of the lab's servers (machines/cslab.nix): home-only machines, the lab manages
# their systems; ank's home in /home/ank, a lean server home without the services that need
# tokens, since it has no home secrets.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      servers = [
        "oppy"
        "spirit"
        "karkinos"
      ];
      home = name: self.homeConfigurations."ank@${name}".config;
      oppy = home "oppy";
    in
    {
      tests.machine-cslab = {
        # Each server's user key comes from its generator and stays an intermediary secret (never
        # decrypted onto the server); the home's secrets are encrypted to it and decrypted with it
        # from ~/.config/neusis. Nothing else is deployed yet.
        test-user-key = {
          expr = map (
            n:
            let
              h = home n;
            in
            {
              pubkey = h.age.rekey.hostPubkey;
              intermediary = h.age.secrets."${n}UserKey".intermediary;
              generated = h.age.secrets."${n}UserKey".generator != null;
              identity = h.age.identityPaths;
              store = baseNameOf h.age.rekey.localStorageDir;
              deployed = lib.attrNames (lib.filterAttrs (_: s: !s.intermediary) h.age.secrets);
            }
          ) servers;
          expected = map (n: {
            pubkey = lib.fileContents ../../secrets/ank/${n}UserKey.pub;
            intermediary = true;
            generated = true;
            identity = [ "/home/ank/.config/neusis/id_ed25519" ];
            store = "ank-${n}";
            deployed = [ ];
          }) servers;
        };

        # A home each, and no system.
        test-homes-only = {
          expr = {
            homes = lib.filter (n: lib.elem (lib.last (lib.splitString "@" n)) servers) (
              builtins.attrNames self.homeConfigurations
            );
            systems = lib.filter (n: lib.elem n servers) (
              builtins.attrNames self.nixosConfigurations ++ builtins.attrNames self.darwinConfigurations
            );
            platform = map (n: self.neusis.machines.${n}.system) servers;
          };
          expected = {
            homes = [
              "ank@karkinos"
              "ank@oppy"
              "ank@spirit"
            ];
            systems = [ ];
            platform = [
              "x86_64-linux"
              "x86_64-linux"
              "x86_64-linux"
            ];
          };
        };

        # ank in /home/ank, each home named after its server; no kitty GUI, and no saarthi node
        # or sandhi, which need home secrets.
        test-lean-home-without-secrets = {
          expr = {
            user = oppy.home.username;
            dir = oppy.home.homeDirectory;
            names = map (n: (home n).ank.host.name) servers;
            kitty = oppy.programs.kitty.enable;
            saarthi = oppy ? services && oppy.services ? saarthi-node;
            failed = t.failedAssertions oppy;
          };
          expected = {
            user = "ank";
            dir = "/home/ank";
            names = servers;
            kitty = false;
            saarthi = false;
            failed = [ ];
          };
        };
      };
    };
}
