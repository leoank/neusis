{
  description = "Typical research dev shell: python + numpy/scipy/pandas";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  outputs = { nixpkgs, ... }:
    let pkgs = nixpkgs.legacyPackages.aarch64-linux; in {
      devShells.aarch64-linux.default = pkgs.mkShell {
        packages = [ (pkgs.python3.withPackages (p: [ p.numpy p.scipy p.pandas p.matplotlib ])) pkgs.uv ];
      };
    };
}
