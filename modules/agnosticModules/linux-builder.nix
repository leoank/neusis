# A linux-builder VM on a nix-darwin host: `neusis.builds.linux-builder.enable`. No machine
# of the fleet enables it: the VM held 24 GB on rogue, whose Linux builds go to the remote
# builders instead.
{ ... }:
{
  flake.darwinModules.builds =
    { config, lib, ... }:
    {
      options.neusis.builds.linux-builder.enable =
        lib.mkEnableOption "an ephemeral linux-builder VM, for Linux builds on this Mac";

      config = lib.mkIf config.neusis.builds.linux-builder.enable {
        nix.linux-builder = {
          enable = true;
          ephemeral = true;
          systems = [
            "x86_64-linux"
            "aarch64-linux"
          ];
          supportedFeatures = [
            "kvm"
            "benchmark"
            "big-parallel"
            "nixos-test"
          ];
          maxJobs = 8;
          config = {
            boot.binfmt.emulatedSystems = [ "x86_64-linux" ];
            nix.settings.sandbox = false;
            virtualisation = {
              darwin-builder = {
                diskSize = 80 * 1024;
                memorySize = 24 * 1024;
              };
              cores = 8;
            };
          };
        };

        launchd.daemons.linux-builder = {
          serviceConfig = {
            StandardOutPath = "/var/log/linux-builder.log";
            StandardErrorPath = "/var/log/linux-builder.log";
          };
        };

      };
    };
}
