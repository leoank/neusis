# Distributed builds — SERVING side (agnostic module).
#
# Part of `nixosModules.builds` and `darwinModules.builds`. Import it on any machine that should
# act as a remote builder, then configure via `neusis.builds.server`:
#
#   imports = [ self.darwinModules.builds ];
#   neusis.builds.server = {
#     enable = true;
#     authorizedKeyFiles = [ ../secrets/common/remote-build.pub ];
#   };
#
# It creates a dedicated, nix-trusted build user whose authorized_keys
# hold the shared build PUBLIC key. Self-contained — no registry or
# flake-level data required, so it's reusable on its own.
{ self, ... }:
{
  flake.systemModules.builds =
    {
      config,
      _class,
      lib,
      ...
    }:
    let
      cfg = config.neusis.builds.server;

      # `users.knownUsers` exists only on nix-darwin, `isSystemUser` only on
      # NixOS, and `optionalAttrs` must omit the foreign keys entirely.
      isDarwin = _class == "darwin";
      isLinux = _class == "nixos";
    in
    {
      imports = [ self.systemModules.context ];

      options.neusis.builds.server = {
        enable = lib.mkEnableOption "nix distributed-builds serving side (dedicated build user)";

        user = lib.mkOption {
          type = lib.types.str;
          default = "nixremote";
          description = "Name of the dedicated, nix-trusted build user created on this builder.";
        };

        uid = lib.mkOption {
          type = lib.types.int;
          default = 601;
          description = ''
            uid for the build user. Only used on nix-darwin (which needs
            an explicit uid to create the account); ignored on NixOS,
            where the user is a dynamically-allocated system user.
          '';
        };

        authorizedKeyFiles = lib.mkOption {
          type = lib.types.listOf lib.types.path;
          default =
            let
              lab = config.neusis.lab;
            in
            lib.optional (lab != null && lab.builds.publicKeyFile != null) lab.builds.publicKeyFile;
          defaultText = lib.literalMD "the lab's `builds.publicKeyFile`";
          example = lib.literalExpression "[ ../../fleet/secrets/common/remote-build.pub ]";
          description = "Public-key files added to the build user's authorized_keys.";
        };

        authorizedKeys = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Inline public-key strings added to the build user's authorized_keys.";
        };

        trust = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Add the build user to `nix.settings.trusted-users`.";
        };
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.enable {
          nix.settings.trusted-users = lib.mkIf cfg.trust [ cfg.user ];
          users.users.${cfg.user}.openssh.authorizedKeys = {
            keyFiles = cfg.authorizedKeyFiles;
            keys = cfg.authorizedKeys;
          };
        })

        (lib.optionalAttrs isLinux {
          users.users.${cfg.user} = lib.mkIf cfg.enable {
            isSystemUser = true;
            group = cfg.user;
            useDefaultShell = true;
          };
          users.groups.${cfg.user} = lib.mkIf cfg.enable { };
        })

        (lib.optionalAttrs isDarwin {
          users.users.${cfg.user} = lib.mkIf cfg.enable {
            uid = cfg.uid;
            home = "/Users/${cfg.user}";
            shell = "/bin/zsh";
          };
          # nix-darwin only manages users it's explicitly told to know about.
          users.knownUsers = lib.mkIf cfg.enable [ cfg.user ];
        })
      ];
    };
}
