{ self, ... }:
{
  # The base of ank's home secrets: agenix-rekey set up with his key (or the machine's user
  # key), the gh token and atuin's sync key and session. Machines that should hold only these
  # (the LMB sparks, hosts/lgspark.nix) take this bundle alone; `secrets` adds the rest.
  flake.neusis.users.ank.hmBundles.secrets-base =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [ self.homeModules.secrets ];

      neusis.secrets = {
        enable = true;
        # ank's own key; a machine with a user key of its own sets it (hosts/curiosity.nix).
        userPubkey = lib.mkDefault "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFH40XzfXPtcTwJ8FHxHXCaEteylFOwtuw5TaY5CZ5NS ank@leoank.me";
        storageBaseDir = ../../secrets/rekeyed;
        masterIdentities = [
          {
            # STRING path → read at `agenix rekey` time, never stored.
            identity = "/Users/ank/.ssh/id_ed25519";
            pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFH40XzfXPtcTwJ8FHxHXCaEteylFOwtuw5TaY5CZ5NS ank@leoank.me";
          }
        ];
      };

      # Placeholder tokens — fill real values with
      # `agenix edit modules/secrets/ank/<name>.age`.
      age.secrets.ghauthToken.rekeyFile = ../../secrets/ank/ghauthToken.age;

      # atuin sync (atuin 18.15): every machine shares one account session and one
      # encryption key, or history synced from one cannot be decrypted on another.
      # Both go where atuin looks for them, so no setting points at the agenix
      # directory (on Darwin that path holds a $(getconf …) atuin cannot expand):
      # - the key at the default key_path, read on every start;
      # - the session as the legacy `session` file, which atuin imports into
      #   meta.db the first time it opens it (18.15 no longer reads `session_path`,
      #   though the docs still list it). A home whose meta.db was made before the
      #   secret existed (curiosity's first boot) needs `rm ~/.local/share/atuin/meta.db`
      #   once; `atuin store purge` then drops records written with a stray key.
      # Taken from rogue's working login (the key and its meta.db session token).
      age.secrets.atuinKey = {
        rekeyFile = ../../secrets/ank/atuinKey.age;
        path = "${config.xdg.dataHome}/atuin/key";
      };
      age.secrets.atuinSession = {
        rekeyFile = ../../secrets/ank/atuinSession.age;
        path = "${config.xdg.dataHome}/atuin/session";
      };
      # Before agenix links the key, atuin would make a key of its own there.
      systemd.user.services.atuin-daemon.Unit = lib.mkIf pkgs.stdenv.hostPlatform.isLinux {
        Wants = [ "agenix.service" ];
        After = [ "agenix.service" ];
      };
    };

  # gh logs in with the ghauthToken home secret, read by gh itself at each run: a login that
  # survives without `gh auth login` on the machine and keeps the token out of every shell's
  # environment. git's https credential helper goes through gh too. For machines without a
  # login of their own (curiosity's live disk, the LMB sparks).
  flake.neusis.users.ank.hmBundles.gh-token-login =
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

  # Secrets bundle — all of ank's agenix-rekey home secrets (personal tokens).
  flake.neusis.users.ank.hmBundles.secrets =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    {
      imports = [
        self.neusis.users.ank.hmBundles.secrets-base
        self.homeModules.signing
      ];

      # ank's code-signing key (neusis-codesign-ank, ADR-0022) on macOS: the home's signing
      # job signs the programs his services register in `neusis.signing.programs` (saarthi's
      # node, sandhi, deskflow-core; ADR-0033). At a fixed path, as the job's script quotes
      # it and the default's $(getconf …) would not expand.
      age.secrets.neusisCodesignAnk = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        rekeyFile = ../../secrets/ank/neusisCodesignAnk.age;
        path = "${config.home.homeDirectory}/.config/neusis/codesign-ank.pem";
      };
      neusis.signing = lib.mkIf pkgs.stdenv.hostPlatform.isDarwin {
        keyFile = config.age.secrets.neusisCodesignAnk.path;
        certFile = ../../secrets/ank/neusisCodesignAnk.crt;
      };

      # Oracle Cloud operator credentials for the terranix stacks
      # (docs/cloud/tutorial.md §1): the API
      # signing key and its ~/.oci/config profile for the provider, and
      # the TF_VAR_* env file the stack wrapper sources (compartment
      # OCID, state passphrase). Placeholders until filled the same way.
      # Files, not symlinks: the OCI CLI checks the mode with lstat, so it reads a symlink's
      # own 0755 and warns that the key is too open; a file gets the secret's 0400.
      age.secrets.ociApiKey = {
        rekeyFile = ../../secrets/ank/ociApiKey.age;
        path = "${config.home.homeDirectory}/.oci/neusis_api_key.pem";
        symlink = false;
      };
      age.secrets.ociConfig = {
        rekeyFile = ../../secrets/ank/ociConfig.age;
        path = "${config.home.homeDirectory}/.oci/config";
        symlink = false;
      };
      age.secrets.ociTfEnv = {
        rekeyFile = ../../secrets/ank/ociTfEnv.age;
        path = "${config.home.homeDirectory}/.config/neusis/tf.env";
      };
      age.secrets.nityaMicrosoftToken = {
        rekeyFile = ../../secrets/ank/nityaMicrosoftPersonalToken.age;
        path = "${config.home.homeDirectory}/.config/nitya/msft_personal_token.json";
      };
      age.secrets.nityaGoogleToken = {
        rekeyFile = ../../secrets/ank/nityaGooglePersonalToken.age;
        path = "${config.home.homeDirectory}/.config/nitya/google_personal_token.json";
      };
      age.secrets.nityaICloudToken = {
        rekeyFile = ../../secrets/ank/nityaICloudPersonalToken.age;
        path = "${config.home.homeDirectory}/.config/nitya/icloud_personal_token.json";
      };
      age.secrets.nityaGoogleClient = {
        rekeyFile = ../../secrets/ank/nityaGoogleClient.age;
        path = "${config.home.homeDirectory}/.config/nitya/google_client.json";
      };

    };
}
