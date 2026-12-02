{
  # The report's Python dev shell (numpy, scipy, pandas, matplotlib, uv), for x86_64-linux,
  # pinned to the same nixpkgs as the sparks' test flakes.
  description = "research dev shell for a cluster node";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010";
  outputs = { nixpkgs, ... }:
    let pkgs = nixpkgs.legacyPackages.x86_64-linux; in {
      devShells.x86_64-linux.default = pkgs.mkShell {
        packages = [ (pkgs.python3.withPackages (p: [ p.numpy p.scipy p.pandas p.matplotlib ])) pkgs.uv ];
      };
    };
}
