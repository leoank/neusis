# Attic binary cache, client side (agnostic module): use an attic cache as a substituter
# and, optionally, push this machine's builds to it.
#
#   imports = [ self.darwinModules.attic ];   # or nixosModules.attic
#   neusis.services.attic = {
#     enable = true;
#     endpoint = "http://spirit:8080";
#     publicKey = "neusis:…";                  # the cache's signing key
#     push = {
#       enable = true;
#       tokenFile = config.age.secrets.atticToken.path;   # a push token for the cache
#     };
#   };
#
# Pushing differs by platform. NixOS runs `attic watch-store`, which pushes every new
# store path (EXP-20261217-06e0c1). On macOS watch-store never sees a new path (the store
# lock files it waits for do not appear there, EXP-20261218-gj3pqx), so darwin uses Nix's
# post-build-hook instead: after each build the daemon hands the outputs to `attic push`,
# in the background, so builds don't wait for the upload and a failed push fails no
# build. The hook pushes only what this machine built, local or remote, never what it
# substituted from a cache.
{ ... }:
{
  flake.agnosticModules.attic =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.services.attic;
      attic = lib.getExe' pkgs.attic-client "attic";
      # read-only client config naming the token file, so nothing has to `attic login`
      configHome = pkgs.writeTextDir "attic/config.toml" ''
        default-server = "neusis"

        [servers.neusis]
        endpoint = "${cfg.endpoint}"
        token-file = "${cfg.push.tokenFile}"
      '';
      target = "neusis:${cfg.cache}";
      hook = pkgs.writeShellScript "neusis-attic-push" ''
        XDG_CONFIG_HOME=${configHome} ${attic} push ${target} $OUT_PATHS \
          >>/var/log/neusis-attic-push.log 2>&1 </dev/null &
      '';
    in
    {
      options.neusis.services.attic = {
        enable = lib.mkEnableOption "an attic binary cache as a substituter";

        endpoint = lib.mkOption {
          type = lib.types.str;
          example = "http://spirit:8080";
          description = "The attic server's URL.";
        };

        cache = lib.mkOption {
          type = lib.types.str;
          default = "neusis";
          description = "The cache on that server.";
        };

        publicKey = lib.mkOption {
          type = lib.types.str;
          example = "neusis:GYg4amFnhei6QLAPrxwyiD3JDPehvSL8ankoWzoJiPw=";
          description = "The cache's public signing key, trusted for what it serves.";
        };

        push = {
          enable = lib.mkEnableOption ''
            pushing this machine's builds to the cache (attic watch-store on NixOS, Nix's
            post-build-hook on darwin)
          '';

          tokenFile = lib.mkOption {
            type = lib.types.str;
            example = "/run/agenix/atticToken";
            description = "File holding an attic token that may push to the cache, readable by root.";
          };
        };
      };

      config = lib.mkIf cfg.enable (
        lib.mkMerge [
          {
            nix.settings = {
              substituters = [ "${cfg.endpoint}/${cfg.cache}" ];
              trusted-public-keys = [ cfg.publicKey ];
              # with the cache down, build instead of failing, and give up on it in seconds
              fallback = lib.mkDefault true;
              connect-timeout = lib.mkDefault 5;
            };
          }
          (lib.mkIf cfg.push.enable (
            lib.optionalAttrs (options ? systemd) {
              systemd.services.attic-watch-store = {
                description = "push new store paths to ${target}";
                wantedBy = [ "multi-user.target" ];
                wants = [ "network-online.target" ];
                after = [ "network-online.target" ];
                environment.XDG_CONFIG_HOME = "${configHome}";
                serviceConfig = {
                  ExecStart = "${attic} watch-store ${target}";
                  Restart = "always";
                  RestartSec = "30s";
                };
              };
            }
            // lib.optionalAttrs (options ? launchd) {
              nix.settings.post-build-hook = "${hook}";
            }
          ))
        ]
      );
    };
}
