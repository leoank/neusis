{
  # Lab-only builds for the attic test (EXP-20261202-t0spmm), salted per run (./salt):
  # hello-lab (closure from cache.nixos.org), big (256 MB random), signed (pre-signed before push).
  description = "lab-only builds for the attic test";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010";
  outputs = { nixpkgs, ... }:
    let
      salt = builtins.replaceStrings [ "\n" ] [ "" ] (builtins.readFile ./salt);
      for = system: let pkgs = nixpkgs.legacyPackages.${system}; in {
        hello-lab = pkgs.hello.overrideAttrs (o: { pname = "hello-lab-${salt}"; });
        big = pkgs.runCommand "lab-big-${salt}" { } "head -c 256M /dev/urandom > $out";
        signed = pkgs.runCommand "lab-signed-${salt}" { } "mkdir -p $out; echo signed ${salt} > $out/s";
      };
    in {
      packages.aarch64-linux = for "aarch64-linux";
      packages.x86_64-linux = for "x86_64-linux";
    };
}
