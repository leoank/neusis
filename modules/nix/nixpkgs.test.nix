# Tests for the nixpkgs part of the nix capability: neusis overlays +
# allowUnfree, usable from a system or a home.
{ self, ... }:
{
  tests =
    {
      t,
      lib,
      pkgs,
      ...
    }:
    let
      enabled.neusis.nix.enable = true;
      overlayCount = builtins.length (builtins.attrValues self.overlays);
      darwin = t.eval.darwin {
        modules = [
          self.darwinModules.nix
          enabled
        ];
      };
      nixos = t.eval.nixos {
        modules = [
          self.nixosModules.nix
          enabled
          # what a module of the system sees
          (
            { pkgs, ... }:
            {
              environment.variables.UNSTABLE = lib.boolToString (pkgs ? unstable);
            }
          )
        ];
      };
      home = t.eval.home {
        modules = [
          self.homeModules.nix
          enabled
        ];
      };
    in
    {
      test-applies-neusis-overlays-and-unfree-on-systems = {
        expr = {
          darwinOverlays = builtins.length darwin.nixpkgs.overlays;
          darwinUnfree = darwin.nixpkgs.config.allowUnfree;
          nixosOverlays = builtins.length nixos.nixpkgs.overlays;
          nixosUnfree = nixos.nixpkgs.config.allowUnfree;
          unstableAvailable = nixos.environment.variables.UNSTABLE;
        };
        expected = {
          darwinOverlays = overlayCount;
          darwinUnfree = true;
          nixosOverlays = overlayCount;
          nixosUnfree = true;
          unstableAvailable = "true";
        };
      };

      test-works-in-a-home-too = {
        expr = {
          overlays = builtins.length home.nixpkgs.overlays >= overlayCount;
          unfree = home.nixpkgs.config.allowUnfree;
        };
        expected = {
          overlays = true;
          unfree = true;
        };
      };

      test-exported-overlays = {
        expr = builtins.attrNames self.overlays;
        expected = [
          "flake-inputs"
          "git-worktree"
          "unstable"
        ];
      };
    };
}
