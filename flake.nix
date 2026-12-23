# DO-NOT-EDIT. This file was auto-generated using github:denful/flake-file.
# Use `nix run .#write-flake` to regenerate it.
{
  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      imports = map inputs.import-tree (
        [ ./modules ] ++ (if builtins.pathExists ./fleet then [ ./fleet ] else [ ])
      );
    };

  inputs = {
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix-rekey = {
      url = "github:oddlama/agenix-rekey";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    anvesana = {
      url = "github:leoank/anvesana";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    bootvine = {
      url = "git+https://codeberg.org/wvhulle/bootvine";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    brew-api = {
      url = "github:BatteredBunny/brew-api";
      flake = false;
    };
    brew-nix = {
      url = "github:BatteredBunny/brew-nix";
      inputs.brew-api.follows = "brew-api";
    };
    comin = {
      url = "github:nlewo/comin/v0.15.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    darwin = {
      url = "github:LnL7/nix-darwin/nix-darwin-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    deskflow-tap = {
      url = "github:deskflow/homebrew-tap";
      flake = false;
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-file.url = "github:denful/flake-file";
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    fresh-apps = {
      url = "github:leoank/fresh-apps.nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    import-tree.url = "github:denful/import-tree";
    jail-nix.url = "sourcehut:~alexdavid/jail.nix";
    llm-agents = {
      url = "github:numtide/llm-agents.nix";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    mac-app-util.url = "github:hraban/mac-app-util";
    nitya = {
      url = "github:leoank/nitya";
      inputs = {
        flake-parts.follows = "flake-parts";
        neusis.follows = "";
        nixpkgs.follows = "nixpkgs-unstable";
        terranix.follows = "terranix";
        yajna.follows = "yajna";
      };
    };
    nix-homebrew.url = "github:zhaofengli-wip/nix-homebrew";
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    nixpkgs-unstable.url = "github:nixos/nixpkgs/nixos-unstable";
    nixvim = {
      url = "github:nix-community/nixvim/nixos-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    pumas-tap = {
      url = "github:graelo/homebrew-tap";
      flake = false;
    };
    saarthi = {
      url = "github:leoank/saarthi";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
    sandhi = {
      url = "github:leoank/sandhi";
      inputs = {
        nixpkgs.follows = "nixpkgs-unstable";
        yajna.follows = "yajna";
      };
    };
    stylix = {
      url = "github:danth/stylix/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    terranix = {
      url = "github:terranix/terranix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    whatcable-tap = {
      url = "github:darrylmorley/homebrew-whatcable";
      flake = false;
    };
    yajna = {
      url = "github:leoank/yajna";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
  };
}
