{
  description = "A small fleet on neusis: one lab, one NixOS machine, one user.";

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
        # `flake.neusis.{users,labs,modules}`, and the configurations and checks built from them
        inputs.neusis.flakeModules.default
        # `tests` and `nix run .#neusis-test`
        inputs.neusis.flakeModules.testing

        ./modules/lab.nix
        ./modules/nightly-reboot/nightly-reboot.nix
        ./modules/nightly-reboot/nightly-reboot.test.nix
      ];
    };
}
