{
  # EXP-20261204-fb3e1p, reused by EXP-20261207-h8n9nd: a stock home-manager home (no XDG
  # redirect) for kumar on lgspark4, pinned to neusis' inputs. The launcher decides where its files land.
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/567a49d1913ce81ac6e9582e3553dd90a955875f";
    home-manager = {
      url = "github:nix-community/home-manager/8427ce843886296bcba163ed3c6ed4368a676362";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix = {
      url = "github:ryantm/agenix/60b6a60f2503f93d131b74c2f7f8600dc6ffbb28";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
  };
  outputs =
    { nixpkgs, home-manager, agenix, ... }:
    {
      homeConfigurations.lgspark4 = home-manager.lib.homeManagerConfiguration {
        pkgs = nixpkgs.legacyPackages.aarch64-linux;
        modules = [
          agenix.homeManagerModules.default
          ./home.nix
        ];
      };
    };
}
