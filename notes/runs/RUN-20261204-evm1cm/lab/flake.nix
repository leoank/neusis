{
  # EXP-20261204-evhv4d: what the spark login shell needs, from neusis' nixpkgs.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/567a49d1913ce81ac6e9582e3553dd90a955875f";
  outputs = { nixpkgs, ... }: {
    packages.aarch64-linux = {
      inherit (nixpkgs.legacyPackages.aarch64-linux) zsh hello;
    };
  };
}
