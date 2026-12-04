# ank's home on curiosity: its name for the services (host.nix), and its own identity, all
# from curiosity's keys rather than ank's: the home secrets, commit signing, GitHub ssh and the
# gh login.
{ self, ... }:
{
  flake.neusis.users.ank.hmBundles.host-curiosity =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      token = config.age.secrets.ghauthToken.path;
    in
    {
      imports = [ self.neusis.users.ank.hmBundles.host ];
      ank.host.name = "curiosity";

      # GNOME draws no title bar for a Wayland client that draws its own, so kitty's hidden
      # decorations (terminal-velocity's Linux default) left a window that could be neither
      # moved nor resized, stuck at kitty's small first size.
      neusis.terminal-velocity.tools.kitty.extraSettings.hide_window_decorations = "no";

      # ank's home secrets (the `secrets` bundle) decrypted with curiosity's own user key, a
      # system secret owned by ank (machines/curiosity.nix) linked as ~/.ssh/id_ed25519
      # (agenix's default identity, and the key ssh logs in to his other machines with: it is
      # in the registry's sshKeys). Rekeyed to that key under rekeyed/hm/ank-curiosity, apart
      # from rogue's. Decrypted into ~/.config/agenix so the paths are fixed (the default
      # lives under $XDG_RUNTIME_DIR).
      neusis.service.secrets.userPubkey = lib.fileContents ../../../secrets/ank/curiosityUserKey.pub;
      age.rekey.localStorageDir = ../../../secrets/rekeyed + "/hm/ank-curiosity";
      age.secretsDir = "${config.home.homeDirectory}/.config/agenix";

      home.file.".ssh/id_ed25519".source =
        config.lib.file.mkOutOfStoreSymlink "/run/agenix/curiosityUserKey";
      home.file.".ssh/id_ed25519.pub".source = ../../../secrets/ank/curiosityUserKey.pub;

      # Commits are signed with curiosity's own key, a home secret; the public half is a
      # signing key on ank's GitHub account and in curiosity's comin signers.
      age.secrets.curiositySigningKey = {
        rekeyFile = ../../../secrets/ank/curiositySigningKey.age;
        generator.script = self.neusis.lib.agenixGenerators.sshKey "ank@leoank.me curiosity";
      };
      neusis.supercharged-git.signingKey = config.age.secrets.curiositySigningKey.path;

      # ssh to GitHub with curiosity's own key, a home secret and an authentication key on
      # ank's GitHub account; IdentitiesOnly so no other key is offered.
      age.secrets.curiosityGithubSshKey = {
        rekeyFile = ../../../secrets/ank/curiosityGithubSshKey.age;
        generator.script = self.neusis.lib.agenixGenerators.sshKey "ank@leoank.me curiosity github";
      };
      programs.ssh = {
        enable = true;
        enableDefaultConfig = false;
        settings."github.com" = {
          IdentityFile = config.age.secrets.curiosityGithubSshKey.path;
          IdentitiesOnly = true;
        };
      };

      # gh logs in with the ghauthToken home secret, read by gh itself at each run: a login
      # that survives the live disk's reboots, without the token in every shell's
      # environment. git's https credential helper goes through gh too.
      programs.gh.package = pkgs.symlinkJoin {
        name = "gh-${pkgs.gh.version}";
        inherit (pkgs.gh) version meta;
        paths = [ pkgs.gh ];
        nativeBuildInputs = [ pkgs.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/gh --run '
            if [ -z "''${GH_TOKEN-}" ] && [ -r ${token} ]; then
              GH_TOKEN=$(<${token}); export GH_TOKEN
            fi'
        '';
      };

      # sandhi's state where machines/curiosity.nix keeps it (/var/lib, restored from and
      # saved to SPARKDATA on the live disk, ADR-0023); not ephemeral, or the tailnet would
      # delete the saved device.
      services.sandhi.stateDir = "/var/lib/sandhi-ank";
    };
}
