# terranix: infrastructure as code in Nix (cloud machines): its input, and the flake-parts module
# consumers import as `flakeModules.terranix` (_terranix.nix) for this flake's own stacks.
# Design: docs/history/cloud-terranix-spec.md.
{ inputs, ... }:
{
  flake-file.inputs.terranix = {
    url = "github:terranix/terranix";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  # not `self`, which cannot be read to say what is imported
  imports = [ (import ./_terranix.nix { neusis = { inherit inputs; }; }) ];
}
