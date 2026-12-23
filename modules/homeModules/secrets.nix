# Neusis secrets service (home-manager).
# Flake-parts module that registers a home-manager module at
# `flake.homeModules.secrets`. It pulls in agenix and agenix-rekey, and agenix-rekey asserts a
# master identity as soon as it is loaded: so the module is imported by name, where there are
# secrets, and is not in the default set.
{ self, inputs, ... }:
{
  flake.homeModules.secrets =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    with lib;
    let
      cfg = config.neusis.secrets;
    in
    {
      # Import agenix and agenix-rekey modules
      imports = [
        self.homeModules.context
        inputs.agenix.homeManagerModules.default
        inputs.agenix-rekey.homeManagerModules.default
      ];
      options.neusis.secrets = {
        enable = mkEnableOption "neusis-managed secrets for this home";
        userPubkey = mkOption {
          type = types.str;
          example = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOy3dC8cCbucumHphroUzZUTKkM0jL3mG3+tkeAWgIdX";
          description = "Home user public key — rekeyed secrets are encrypted to it.";
        };
      }
      // import ../lib/_secrets-options.nix {
        inherit lib;
        inherit (config.neusis) lab;
      };

      config = mkMerge [
        (lib.mkIf cfg.enable {
          # Configure agenix
          age.rekey = {
            # agenix-rekey calls the target pubkey `hostPubkey` in every
            # context (there is no `userPubkey`); for a home config it's the
            # user's key.
            hostPubkey = cfg.userPubkey;
            masterIdentities = cfg.masterIdentities;
            storageMode = "local";
            # Home configs have no `networking.hostName`; key the store by
            # user instead (works in both integrated and standalone HM). A
            # second home of the same user with its own key sets its own dir.
            localStorageDir = lib.mkDefault (cfg.storageBaseDir + "/hm/${config.home.username}");
          };
        })

        # On darwin agenix decrypts into $(getconf DARWIN_USER_TEMP_DIR), which macOS's
        # dirhelper empties of files older than 3 days (daily at 03:35), so secrets vanish
        # 3 days after a decryption unless read (EXP-20261202-kw4ca5). Use ~/.config/agenix
        # and agenix.d instead, side by side as under $XDG_RUNTIME_DIR on Linux.
        (lib.mkIf (cfg.enable && pkgs.stdenv.hostPlatform.isDarwin) {
          age.secretsDir = lib.mkDefault "${config.xdg.configHome}/agenix";
          age.secretsMountPoint = lib.mkDefault "${config.xdg.configHome}/agenix.d";
        })

        # agenix's darwin agent (`activate-agenix`) as shipped has KeepAlive
        # { Crashed = false; SuccessfulExit = false; }; launchd reads
        # `Crashed = false` as "restart when it did not crash", so it
        # re-decrypts every secret about every 10 s. And a run killed after
        # age opened its output (a switch's bootout, a logout) leaves a
        # read-only <name>.tmp in the next generation that every later run
        # fails on. Restart only on failure, and clear unfinished
        # generations before the mount script runs (it gets the script as
        # $0). Shown on rogue by EXP-20261124-g1ym5w. Upstream: ryantm/agenix
        # #372 (fix in PR #352) and #463; drop this when both are fixed.
        (lib.mkIf (cfg.enable && config.age.enable && pkgs.stdenv.hostPlatform.isDarwin) {
          launchd.agents.activate-agenix.config = {
            KeepAlive = lib.mkForce { SuccessfulExit = false; };
            ProgramArguments = lib.mkBefore [
              "/bin/sh"
              "-c"
              ''
                cur=$(basename "$(readlink "${config.age.secretsDir}")" 2>/dev/null) || cur=
                for g in "${config.age.secretsMountPoint}"/*; do
                  [ -e "$g" ] && [ "''${g##*/}" != "$cur" ] && rm -rf "$g"
                done
                exec "$0"
              ''
            ];
          };
        })
      ];
    };
}
