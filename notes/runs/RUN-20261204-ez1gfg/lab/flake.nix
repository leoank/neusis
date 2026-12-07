{
  # EXP-20261204-ez0kmz: a standalone home-manager home per spark, pinned to neusis' inputs.
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/567a49d1913ce81ac6e9582e3553dd90a955875f";
    home-manager = {
      url = "github:nix-community/home-manager/8427ce843886296bcba163ed3c6ed4368a676362";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };
  outputs =
    { nixpkgs, home-manager, ... }:
    let
      pkgs = nixpkgs.legacyPackages.aarch64-linux;
      root = ".neusis-exp"; # the real home would use .neusis
      mk =
        extra: host:
        home-manager.lib.homeManagerConfiguration {
          inherit pkgs;
          modules = [
            ./shared-home.nix
            ./home.nix
            { neusis.sharedHome = { inherit host root; }; }
            extra
          ];
        };
      hosts = [ "lgspark1" "lgspark4" "lgspark5" ];
    in
    {
      homeConfigurations = nixpkgs.lib.genAttrs hosts (mk { });
      # H1: the same home with home-manager's ~/.zshenv left on; the assertion must fire
      leaky = mk { home.file.".zshenv".enable = nixpkgs.lib.mkOverride 10 true; } "lgspark4";
    };
}
