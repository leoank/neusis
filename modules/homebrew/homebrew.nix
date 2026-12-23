# Homebrew on a Mac, installed and pinned by nix-homebrew. What to install with it is the
# machine's (nix-darwin's `homebrew.*`).
{ inputs, ... }:
{
  flake-file.inputs = {
    nix-homebrew = {
      url = "github:zhaofengli-wip/nix-homebrew";
    };
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
  };

  flake.darwinModules.homebrew =
    { config, lib, ... }:
    {
      imports = [ inputs.nix-homebrew.darwinModules.nix-homebrew ];

      options.neusis.homebrew.enable = lib.mkEnableOption "Homebrew managed by nix-homebrew, with its taps pinned as flake inputs";

      # A machine adds its own taps to `nix-homebrew.taps`; none can be added by hand.
      config = lib.mkIf config.neusis.homebrew.enable {
        nix-homebrew = {
          enable = true;
          user = config.system.primaryUser;
          taps = {
            "homebrew/homebrew-core" = inputs.homebrew-core;
            "homebrew/homebrew-cask" = inputs.homebrew-cask;
          };
          mutableTaps = false;
          autoMigrate = true;
        };
      };
    };
}
