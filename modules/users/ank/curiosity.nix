# ank's own identity on curiosity: its home secrets, commit signing, GitHub ssh and gh login,
# all from curiosity's keys rather than ank's.
{ self, ... }:
{
  # ank's home secrets on curiosity: decrypted with curiosity's own user key, a system secret
  # owned by ank (machines/curiosity.nix) linked as ~/.ssh/id_ed25519 (agenix's default
  # identity, and the key ssh logs in to his other machines with: it is in the registry's
  # sshKeys). Rekeyed to that key under rekeyed/hm/ank-curiosity, apart from rogue's. Decrypted
  # into ~/.config/agenix so the paths are fixed (the default lives under $XDG_RUNTIME_DIR).
  flake.neusis.users.ank.hmBundles.secrets-curiosity =
    { config, lib, ... }:
    {
      imports = [ self.neusis.users.ank.hmBundles.secrets ];

      neusis.service.secrets.userPubkey = lib.fileContents ../../secrets/ank/curiosityUserKey.pub;
      age.rekey.localStorageDir = ../../secrets/rekeyed + "/hm/ank-curiosity";
      age.secretsDir = "${config.home.homeDirectory}/.config/agenix";

      home.file.".ssh/id_ed25519".source =
        config.lib.file.mkOutOfStoreSymlink "/run/agenix/curiosityUserKey";
      home.file.".ssh/id_ed25519.pub".source = ../../secrets/ank/curiosityUserKey.pub;
    };

  # Commits on curiosity are signed with curiosity's own key, a home secret (secrets-curiosity);
  # the public half is a signing key on ank's GitHub account and in curiosity's comin signers.
  flake.neusis.users.ank.hmBundles.git-signing-curiosity =
    { config, ... }:
    {
      age.secrets.curiositySigningKey = {
        rekeyFile = ../../secrets/ank/curiositySigningKey.age;
        generator.script = self.neusis.lib.agenixGenerators.sshKey "ank@leoank.me curiosity";
      };
      neusis.supercharged-git.signingKey = config.age.secrets.curiositySigningKey.path;
    };

  # ssh to GitHub from curiosity with curiosity's own key, a home secret (secrets-curiosity) and
  # an authentication key on ank's GitHub account; IdentitiesOnly so no other key is offered.
  flake.neusis.users.ank.hmBundles.github-ssh-curiosity =
    { config, ... }:
    {
      age.secrets.curiosityGithubSshKey = {
        rekeyFile = ../../secrets/ank/curiosityGithubSshKey.age;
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
    };

  # gh on curiosity logs in with the ghauthToken home secret (secrets-curiosity), read by gh
  # itself at each run: a login that survives the live disk's reboots, without the token in
  # every shell's environment. git's https credential helper goes through gh too.
  flake.neusis.users.ank.hmBundles.gh-curiosity =
    { config, pkgs, ... }:
    let
      token = config.age.secrets.ghauthToken.path;
    in
    {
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
    };
}
