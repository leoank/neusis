{
  description = "Minimal standalone home-manager config for lgspark1 tests";
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };
  outputs = { nixpkgs, home-manager, ... }: {
    homeConfigurations.test = home-manager.lib.homeManagerConfiguration {
      pkgs = nixpkgs.legacyPackages.aarch64-linux;
      modules = [{
        home.username = "kumar";
        home.homeDirectory = "/lmb/home/kumar/nix-eval/fakehome"; # never activated, only built
        home.stateVersion = "25.05";
        home.packages = with nixpkgs.legacyPackages.aarch64-linux; [ ripgrep fd jq htop ];
        programs.git.enable = true;
        programs.neovim.enable = true;
        programs.zsh.enable = true;
      }];
    };
  };
}
