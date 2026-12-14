# Invariants of the lab's servers (machines/cslab.nix): home-only machines, the lab manages
# their systems; ank's home in /home/ank, a lean server home with saarthi's node and sandhi.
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
        # Each home updates itself like comin (ADR-0031): deploy/canary, or its own testing
        # branch when that is on top of it, signed by an anklab signer, building its own config.
        test-follows-canary-and-testing = {
          expr = map (
            n:
            let
              u = (home n).neusis.home-update;
            in
            {
              inherit (u)
                enable
                configName
                branch
                testingBranch
                ;
              signers = map (x: x.principal) u.signers;
            }
          ) servers;
          expected = map (n: {
            enable = true;
            configName = "ank@${n}";
            branch = "deploy/canary";
            testingBranch = "testing-${n}";
            signers = map (x: x.principal) self.neusis.registry.signers.anklab;
          }) servers;
        };

        # Each server's user key comes from its generator and stays an intermediary secret (never
        # decrypted onto the server); the home's secrets are encrypted to it and decrypted with it
        # from ~/.config/neusis: the node's token and the leoank keys of saarthi and sandhi.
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
            deployed = lib.sort lib.lessThan (
              [
                "saarthi${lib.toUpper (lib.substring 0 1 n) + lib.substring 1 (-1) n}NodeToken"
                "saarthiNodeTailnetKey"
                "sandhiLeoankTsAuthKey"
              ]
              # anklab-iroh on karkinos first
              ++ lib.optional (n == "karkinos") "sandhiIrohKey"
            );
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

        # ank in /home/ank, each home named after its server; no kitty GUI. saarthi's node and
        # sandhi as user services that start after agenix, on leoank as <tool>-<server>, and no
        # `saarthi ctl` config, which could not reach the hub from the lab's tailnet.
        test-lean-home-without-secrets = {
          expr = {
            user = oppy.home.username;
            dir = oppy.home.homeDirectory;
            names = map (n: (home n).ank.host.name) servers;
            kitty = oppy.programs.kitty.enable;
            saarthi = {
              inherit (oppy.services.saarthi-node) enable name hub;
              tailnet = oppy.services.saarthi-node.tailnet.enable;
              afterAgenix = oppy.systemd.user.services.saarthi-node.Unit.After;
            };
            sandhi = {
              inherit (oppy.services.sandhi) enable;
              hostname = oppy.services.sandhi.backends.leoank.tailnet.hostname;
              afterAgenix = oppy.systemd.user.services.sandhi.Unit.After;
            };
            ctl = oppy.xdg.configFile ? "saarthi/ctl.toml";
            failed = t.failedAssertions oppy;
          };
          expected = {
            user = "ank";
            dir = "/home/ank";
            names = servers;
            kitty = false;
            saarthi = {
              enable = true;
              name = "oppy";
              hub = "http://saarthi-hub:7700";
              tailnet = true;
              afterAgenix = [ "agenix.service" ];
            };
            sandhi = {
              enable = true;
              hostname = "sandhi-oppy";
              afterAgenix = [ "agenix.service" ];
            };
            ctl = false;
            failed = [ ];
          };
        };
      };
    };
}
