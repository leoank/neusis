{
  # x86_64-linux binaries for running Nix in SLURM jobs (EXP-20261202-pfp5z8): a static nix and
  # nix-user-chroot, which binds a directory to /nix in a user namespace (allowed on the cluster).
  description = "static nix and nix-user-chroot for the LMB cluster";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";
  outputs = { nixpkgs, ... }:
    let s = nixpkgs.legacyPackages.x86_64-linux; in {
      packages.x86_64-linux = {
        nix = s.nixStatic;
        nix-user-chroot = s.pkgsStatic.nix-user-chroot;
      };
    };
}
