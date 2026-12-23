# ank's home on the lab's servers (machines/cslab.nix): user ank in /home/ank on a NixOS
# system the lab manages. One host bundle per server, `host-<name>`, naming the machine. The home
# updates itself from deploy/canary or testing-<name> (homeModules/home-update.nix, ADR-0031).
#
# Each server has a user key of its own for ank's home secrets (the host keys are the lab's and
# root-only): `<name>UserKey`, made by its agenix generator (`agenix generate`) and kept only
# encrypted to ank's master key, as an intermediary secret that is never decrypted onto the
# server by agenix. Its private half is put at ~/.config/neusis/id_ed25519 on the server once,
# by hand; its public half is `secrets/ank/<name>UserKey.pub`.
#
# saarthi's node (`saarthi<Name>NodeToken`, minted on the hub's admin page) and sandhi run as
# systemd user services, both on ank's leoank tailnet through their own tsnet identities. No
# `saarthi ctl` here: it reaches the hub by its system-tailnet name, and these servers are on
# the lab's tailnet, so no client token either.
{ self, lib, ... }:
let
  servers = [
    "oppy"
    "spirit"
    "karkinos"
  ];
  bundle =
    name:
    { config, ... }:
    {
      imports = [
        self.neusis.users.ank.hmBundles.host
        self.homeModules.secrets
        self.homeModules.home-update
      ];
      ank.host.name = name;
      ank.host.saarthiCtl = false;
      # anklab-iroh, the iroh backend (services/sandhi.nix)
      ank.host.sandhiIroh = true;

      neusis.secrets = {
        enable = true;
        storageBaseDir = ../../../secrets/rekeyed;
        userPubkey = lib.fileContents ../../../secrets/ank/${name}UserKey.pub;
        masterIdentities = [
          {
            # STRING path → read at `agenix rekey` time, never stored.
            identity = "/Users/ank/.ssh/id_ed25519";
            pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFH40XzfXPtcTwJ8FHxHXCaEteylFOwtuw5TaY5CZ5NS ank@leoank.me";
          }
        ];
      };
      age.rekey.localStorageDir = ../../../secrets/rekeyed + "/hm/ank-${name}";
      age.identityPaths = [ "${config.home.homeDirectory}/.config/neusis/id_ed25519" ];

      # It updates itself like comin (ADR-0031): deploy/canary, rogue's group, or its own
      # testing-<name> when that is on top of it, signed by an anklab signer. Only ank's home,
      # so canary is fine here; CI does not build these homes, each server builds its own.
      neusis.home-update = {
        enable = true;
        configName = "ank@${name}";
        branch = "deploy/canary";
        testingBranch = "testing-${name}";
        signers = self.neusis.registry.signers.anklab;
      };

      age.secrets."${name}UserKey" = {
        rekeyFile = ../../../secrets/ank/${name}UserKey.age;
        generator.script = self.neusis.lib.agenixGenerators.sshKey "ank@${name}";
        intermediary = true;
      };
    };
in
{
  flake.neusis.users.ank.hmBundles = lib.listToAttrs (
    map (name: lib.nameValuePair "host-${name}" (bundle name)) servers
  );
}
