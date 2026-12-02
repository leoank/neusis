{
  # Lab-only builds for EXP-20261202-rabxdn, salted per run (./salt) so every path is new:
  # hello-lab (closure from cache.nixos.org), big1..5 (non-deterministic: two builds never
  # agree), top -> dep (a reference inside the cache). For aarch64 (sparks) and x86_64 (SLURM).
  description = "lab-only builds for the Ceph cache follow-ups";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010";
  outputs = { nixpkgs, ... }:
    let
      salt = builtins.replaceStrings [ "\n" ] [ "" ] (builtins.readFile ./salt);
      for = system:
        let
          pkgs = nixpkgs.legacyPackages.${system};
          dep = pkgs.runCommand "lab-dep-${salt}" { } "mkdir -p $out; echo dep ${salt} > $out/dep";
          big = i: pkgs.runCommand "lab-big${toString i}-${salt}" { } "head -c 64M /dev/urandom > $out";
        in {
          hello-lab = pkgs.hello.overrideAttrs (o: { pname = "hello-lab-${salt}"; });
          inherit dep;
          top = pkgs.runCommand "lab-top-${salt}" { } "mkdir -p $out; ln -s ${dep} $out/dep; echo top > $out/top";
        } // builtins.listToAttrs (map (i: { name = "big${toString i}"; value = big i; }) [ 1 2 3 4 5 ]);
    in {
      packages.aarch64-linux = for "aarch64-linux";
      packages.x86_64-linux = for "x86_64-linux";
    };
}
