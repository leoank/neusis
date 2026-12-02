{
  # Builds no public cache has, for the shared-cache test of EXP-20261202-paxk6w: nixpkgs' hello
  # renamed (so built from source, against the toolchain the sparks already hold from S6), in
  # two variants so each sharing route gets a path the receiving spark has never seen.
  description = "lab-only builds for the spark cache test";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010";
  outputs = { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.aarch64-linux;
      lab = tag: pkgs.hello.overrideAttrs (o: {
        pname = "hello-lab-${tag}";
        postInstall = (o.postInstall or "") + ''
          mkdir -p $out/share && echo "built on $(hostname) for the ${tag} route" > $out/share/built-on
        '';
      });
    in {
      packages.aarch64-linux = {
        via-ceph = lab "ceph";
        via-ssh = lab "ssh";
      };
    };
}
