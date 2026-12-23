{ inputs, ... }:
{
  # Inputs related to secrets
  flake-file.inputs = {
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    agenix = {
      url = "github:ryantm/agenix";
      inputs.nixpkgs.follows = "nixpkgs";
      #inputs.darwin.follows = "darwin";
    };
    agenix-rekey = {
      url = "github:oddlama/agenix-rekey";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  # What consumers import as `flakeModules.agenix`. Not `self`, which cannot be read to say what
  # is imported.
  imports = [ (import ./_agenix.nix { neusis = { inherit inputs; }; }) ];
}
