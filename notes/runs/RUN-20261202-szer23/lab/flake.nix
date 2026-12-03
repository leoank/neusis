{
  # Lab-only builds for the prune test (EXP-20261202-szdwjv), salted per run (./salt): hello-lab
  # (its closure is glibc and friends), top -> dep, top2 -> dep2, big1, big2 (8 MB random each).
  description = "lab-only builds for the cache prune test";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010";
  outputs = { nixpkgs, ... }:
    let
      salt = builtins.replaceStrings [ "\n" ] [ "" ] (builtins.readFile ./salt);
      pkgs = nixpkgs.legacyPackages.aarch64-linux;
      leaf = n: pkgs.runCommand "lab-${n}-${salt}" { } "mkdir -p $out; echo ${n} ${salt} > $out/${n}";
      over = n: d: pkgs.runCommand "lab-${n}-${salt}" { } "mkdir -p $out; ln -s ${d} $out/dep; echo ${n} > $out/${n}";
      big = n: pkgs.runCommand "lab-${n}-${salt}" { } "head -c 8M /dev/urandom > $out";
    in {
      packages.aarch64-linux = rec {
        hello-lab = pkgs.hello.overrideAttrs (o: { pname = "hello-lab-${salt}"; });
        dep = leaf "dep"; top = over "top" dep;
        dep2 = leaf "dep2"; top2 = over "top2" dep2;
        big1 = big "big1"; big2 = big "big2";
      };
    };
}
