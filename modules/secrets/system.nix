# Neusis secrets service (agenix-rekey).
#
# Registered at `flake.systemModules.secrets` and re-exported to
# `flake.nixosModules.secrets` / `flake.darwinModules.secrets`.
#
# It imports agenix and agenix-rekey for the platform itself, and agenix-rekey asserts a
# master identity as soon as it is loaded: so the module is imported by name, where there are
# secrets, and is not in the default sets. The builders import and enable it for a machine whose
# lab has `secrets`, which are the defaults here; outside a lab set
# `neusis.secrets.{enable,hostPubkey,masterIdentities,storageBaseDir}`.
{ self, inputs, ... }:
{
  flake.systemModules.secrets =
    {
      _class,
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
      imports = [
        self.systemModules.context
        inputs.agenix."${_class}Modules".default
        inputs.agenix-rekey."${_class}Modules".default
      ];

      options.neusis.secrets = {
        enable = mkEnableOption "neusis-managed secrets service";

        hostPubkey = mkOption {
          type = types.str;
          default =
            if config.neusis.host != null then
              config.neusis.host.hostPubkey
            else
              throw "neusis.secrets.hostPubkey: not set, and this machine is in no lab";
          defaultText = literalMD "the machine's `hostPubkey` in its lab";
          example = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOy3dC8cCbuc...";
          description = "This host's SSH public key — agenix-rekey encrypts this host's secrets to it.";
        };

        rootUserPassPath = mkOption {
          type = types.nullOr types.path;
          default = null;
          example = "../secrets/common/hashedInitialPassword.age";
          description = "rekeyFile holding the root password hash. NixOS only; ignored on darwin.";
        };

        remoteBuildKeyFile = mkOption {
          type = types.nullOr types.path;
          default =
            if config.neusis.lab != null && (config.neusis.builds.client.enable or false) then
              config.neusis.lab.builds.keyFile
            else
              null;
          defaultText = literalMD "the lab's `builds.keyFile`, where `neusis.builds.client` is enabled";
          example = literalExpression "../secrets/common/remote-build-key.age";
          description = ''
            rekeyFile for the shared distributed-build SSH key, exposed
            as `age.secrets.remoteBuildKey` at `/etc/nix/remote-build-key`
            (consumed by `neusis.builds.client`). `null` (the default)
            declares no such secret.
          '';
        };
      }
      // import ./_options.nix {
        inherit lib;
        inherit (config.neusis) lab;
      };

      config = mkIf cfg.enable (mkMerge [
        {
          age.rekey = {
            hostPubkey = cfg.hostPubkey;
            masterIdentities = cfg.masterIdentities;
            storageMode = "local";
            localStorageDir = cfg.storageBaseDir + "/${config.networking.hostName}";
          };
        }

        # Shared build-user private key for nix distributed builds
        # (consumed by `neusis.builds.client.sshKey`), when one is named.
        (mkIf (cfg.remoteBuildKeyFile != null) {
          age.secrets.remoteBuildKey = {
            rekeyFile = cfg.remoteBuildKeyFile;
            path = "/etc/nix/remote-build-key";
            mode = "0400";
            owner = "root";
          };
        })

        # Root password is a NixOS concept; nix-darwin manages root
        # differently, so only wire it on Linux.
        (mkIf (pkgs.stdenv.hostPlatform.isLinux && cfg.rootUserPassPath != null) {
          age.secrets.neusis-root-pw-hash.rekeyFile = cfg.rootUserPassPath;
          users.users.root.hashedPasswordFile = config.age.secrets.neusis-root-pw-hash.path;
        })
      ]);
    };
}
