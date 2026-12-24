# NVIDIA's driver for a machine that computes on its GPUs, and containers that see them.
#
# Headless (the default) loads the driver without a display: no mode setting, no X, no settings
# program, and `nvidia-persistenced` keeps the GPUs initialised between jobs.
{ ... }:
{
  flake.nixosModules.nvidia =
    { config, lib, ... }:
    let
      cfg = config.neusis.nvidia;
    in
    {
      options.neusis.nvidia = {
        enable = lib.mkEnableOption "NVIDIA's driver for computing";

        branch = lib.mkOption {
          type = lib.types.str;
          example = "dc_580";
          description = ''
            The branch of the driver, a name in nixpkgs' `nvidiaPackages`. It follows from the
            cards and from the CUDA the users run, so it has no default; the `dc_` branches are the
            data centre's, supported the longest.
          '';
        };

        headless = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether the GPUs only compute. False on a machine with a desktop on them.";
        };

        openModules = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "NVIDIA's open kernel modules, which the newest cards require and old ones lack.";
        };

        cuda = {
          enable = lib.mkEnableOption "CUDA in every package that has the choice. They are not in NixOS's cache, so they are built";
          capabilities = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            example = [ "9.0" ];
            description = "Build only for GPUs of these compute capabilities, which takes much less time.";
          };
        };
      };

      config = lib.mkIf cfg.enable {
        # the name is history: this selects the driver, with or without X
        services.xserver.videoDrivers = [ "nvidia" ];

        hardware.graphics = {
          enable = true;
          enable32Bit = config.nixpkgs.hostPlatform.isx86_64;
        };
        hardware.nvidia = {
          inherit (cfg) branch;
          open = cfg.openModules;
          modesetting.enable = !cfg.headless;
          nvidiaSettings = !cfg.headless;
          videoAcceleration = !cfg.headless;
          nvidiaPersistenced = cfg.headless;
        };
        hardware.nvidia-container-toolkit.enable = config.virtualisation.podman.enable;

        nixpkgs.config = {
          allowUnfree = true;
          nvidia.acceptLicense = true;
        }
        // lib.optionalAttrs cfg.cuda.enable (
          {
            cudaSupport = true;
          }
          // lib.optionalAttrs (cfg.cuda.capabilities != [ ]) {
            cudaCapabilities = cfg.cuda.capabilities;
          }
        );
      };
    };
}
