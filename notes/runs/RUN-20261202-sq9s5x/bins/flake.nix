{
  # Static iperf3 for the sparks (aarch64) and hex/hal/max/the cluster (x86_64): runs without /nix.
  description = "static iperf3 for the LMB network tests";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010";
  outputs = { nixpkgs, ... }: {
    packages.aarch64-linux.iperf3 = nixpkgs.legacyPackages.aarch64-linux.pkgsStatic.iperf3;
    packages.x86_64-linux.iperf3 = nixpkgs.legacyPackages.x86_64-linux.pkgsStatic.iperf3;
  };
}
