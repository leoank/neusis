{
  # EXP-20261207-k9yf4e: the supervisors under test, from neusis' nixpkgs pin.
  inputs.nixpkgs.url = "github:NixOS/nixpkgs/567a49d1913ce81ac6e9582e3553dd90a955875f";
  outputs =
    { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.aarch64-linux;
    in
    {
      packages.aarch64-linux = {
        inherit (pkgs) dinit process-compose;
      };
    };
}
