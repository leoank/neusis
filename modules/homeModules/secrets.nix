# Neusis secrets service (home-manager).
# Flake-parts module that registers a home-manager module at
# `flake.homeModules.secrets`. Importing it opts the user into
# neusis-managed secrets handling: it pulls in agenix + agenix-rekey, and
# agenix-rekey requires `age.rekey.masterIdentities` whenever it is
# loaded, so the module cannot be imported and left disabled. `enable`
# therefore defaults to `true`; setting it to `false` fails with a clear
# assertion instead of agenix-rekey's.
{ ... }:
{
  flake.homeModules.secrets =
    {
      config,
      lib,
      pkgs,
      inputs,
      ...
    }:
    with lib;
    let
      cfg = config.neusis.service.secrets;
    in
    {
      # Import agenix and agenix-rekey modules
      imports = [
        inputs.agenix.homeManagerModules.default
        inputs.agenix-rekey.homeManagerModules.default
      ];
      options.neusis.service.secrets = {
        enable = mkOption {
          type = types.bool;
          default = true;
          description = ''
            Whether neusis manages this home's secrets. Defaults to `true`
            because importing this module already loads agenix-rekey, which
            must be configured; to opt out, drop the import rather than
            setting this to `false`.
          '';
        };
        userPubkey = mkOption {
          type = types.str;
          example = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOy3dC8cCbucumHphroUzZUTKkM0jL3mG3+tkeAWgIdX";
          description = "Home user public key — rekeyed secrets are encrypted to it.";
        };
        masterIdentities = mkOption {
          type = types.listOf types.raw;
          # No default — the consumer states its own master identity
          # (whose private half decrypts every rekeyFile).
          example = literalExpression ''
            [ { identity = "/Users/you/.ssh/id_ed25519"; pubkey = "ssh-ed25519 AAAA... you@host"; } ]
          '';
          description = ''
            agenix-rekey master identities used to decrypt rekeyFiles and
            re-encrypt them on `agenix rekey`. Prefer the
            `{ identity; pubkey; }` form with `identity` as a STRING path
            to the private key, so it is read at rekey time and never
            copied into the nix store.
          '';
        };
      };

      config = mkMerge [
        {
          assertions = [
            {
              assertion = cfg.enable;
              message = ''
                neusis.service.secrets cannot be disabled once imported: the
                agenix-rekey module it pulls in requires rekey configuration.
                Remove `self.homeModules.secrets` from the imports instead.
              '';
            }
          ];
        }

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
            localStorageDir = lib.mkDefault (../secrets/rekeyed + "/hm/${config.home.username}");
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
