{
  # CUDA programs for the cluster GPU test (x86_64), as for the GB10 test of EXP-20261202-paxkzz, from nixos-unstable with CUDA enabled,
  # the configuration cache.nixos-cuda.org builds (allowUnfree, cudaSupport, default capabilities).
  description = "CUDA test programs for the sparks";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  outputs = { nixpkgs, ... }:
    let
      pkgs = import nixpkgs {
        system = "x86_64-linux";
        config = { allowUnfree = true; cudaSupport = true; };
      };
    in {
      packages.x86_64-linux = {
        samples = pkgs.cudaPackages.cuda-samples; # deviceQuery among them
        saxpy = pkgs.cudaPackages.saxpy;
        torch = pkgs.python3.withPackages (p: [ p.torch ]);
      };
    };
}
