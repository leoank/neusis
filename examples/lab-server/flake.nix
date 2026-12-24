{
  description = "A lab's shared GPU server on neusis: ZFS, shared data, an access model, metrics.";

  # The pins a fleet owns. Everything else neusis's modules need, it brings with it.
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    neusis = {
      url = "github:leoank/neusis";
      # so that a module tested there is tested on the packages it runs with here
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.home-manager.follows = "home-manager";
    };
  };

  outputs =
    inputs:
    inputs.flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "x86_64-linux"
        "aarch64-darwin" # to run the tests from a Mac
      ];

      imports = [
        inputs.neusis.flakeModules.default
        inputs.neusis.flakeModules.testing

        ./modules/lab.nix
        ./modules/server.nix
        ./modules/server.test.nix
      ];
    };
}
