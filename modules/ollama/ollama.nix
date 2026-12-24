# Language models for a machine's users with ollama, on loopback only: it has no accounts, so
# whoever reaches it can use and delete every model. From elsewhere, forward its port over ssh.
#
# With `modelsDir` in the shared data (`neusis.shared-data`) the models are where everyone can
# read them, and it waits until that is mounted and laid out.
{ ... }:
{
  flake.nixosModules.ollama =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.ollama;
      shared = config.neusis.shared-data or { enable = false; };
      inShared = shared.enable && cfg.modelsDir != null && lib.hasPrefix "${shared.root}/" cfg.modelsDir;
    in
    {
      options.neusis.ollama = {
        enable = lib.mkEnableOption "ollama for the machine's users";
        modelsDir = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "/work/tools/ollama";
          description = "Where the models are; by default in ollama's own state directory.";
        };
        models = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Models to fetch once it runs.";
        };
      };

      config = lib.mkIf cfg.enable {
        services.ollama = {
          enable = true;
          host = "127.0.0.1";
          loadModels = cfg.models;
          # a user of its own, to be in the group that shares the data
          user = "ollama";
          package = lib.mkIf (config.neusis.nvidia.enable or false) (lib.mkDefault pkgs.ollama-cuda);
        }
        // lib.optionalAttrs (cfg.modelsDir != null) { inherit (cfg) modelsDir; };

        users.users.ollama.extraGroups = lib.mkIf inShared [ shared.group.name ];
        systemd.services.ollama = lib.mkIf inShared {
          requires = [ "neusis-shared-data.service" ];
          after = [ "neusis-shared-data.service" ];
        };
      };
    };
}
