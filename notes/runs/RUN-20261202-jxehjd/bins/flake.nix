{
  # aarch64-linux binaries copied to lgspark1 for EXP-20261202-jvnbjz: proot in three versions
  # and a static nix. nixpkgs is the rev of the report's test flakes (pydev-test, hm-test).
  #
  # nixpkgs' pkgsStatic.proot does not build at this rev (static talloc's waf configure fails
  # its large-file check, with or without getconf), and nix-portable gave up on it too. So:
  # - proot-5_4: Alpine's proot-static 5.4.0-r2, the build nix-portable ships (the report's baseline);
  # - proot-5_5, proot-termux: glibc builds, shipped with their libraries in lib/, their
  #   interpreter fixed to ${prefix}/lib, where run.sh copies each bundle on lgspark1.
  description = "proot variants and a static nix for the lgspark1 proot experiment";
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010";
    proot-5_5 = { url = "github:proot-me/proot/v5.5.0"; flake = false; };
    proot-termux = { url = "github:termux/proot/c0b2d098469a64a88c0a7e240b1a1dc252988cdb"; flake = false; };
  };
  outputs = { nixpkgs, proot-5_5, proot-termux, ... }:
    let
      pkgs = nixpkgs.legacyPackages.aarch64-linux;
      prefix = "/ssd/kumar/proot-exp/bin";
      build = name: src: (pkgs.proot.override { enablePython = false; }).overrideAttrs {
        pname = "proot-${name}";
        version = name;
        inherit src;
      };
      # proot plus the shared libraries it loads, runnable from ${prefix}/<name> without a store
      bundle = name: src:
        let p = build name src; dir = "${prefix}/${name}"; in
        pkgs.runCommand "proot-${name}-bundle" { nativeBuildInputs = [ pkgs.patchelf ]; } ''
          mkdir -p $out/bin $out/lib
          cp ${p}/bin/proot $out/bin/proot
          chmod u+w $out/bin/proot
          for l in $(ldd $out/bin/proot | grep -oE '/nix/store/[^ ]+'); do cp -L "$l" $out/lib/; done
          chmod u+w $out/lib/*
          interp=$(basename $(patchelf --print-interpreter $out/bin/proot))
          patchelf --set-interpreter ${dir}/lib/$interp --set-rpath ${dir}/lib $out/bin/proot
          for l in $out/lib/*; do patchelf --set-rpath ${dir}/lib "$l" 2>/dev/null || true; done
        '';
    in {
      packages.aarch64-linux = {
        proot-5_4 = pkgs.runCommand "proot-5_4-alpine" {
          src = pkgs.fetchurl {
            url = "https://dl-cdn.alpinelinux.org/alpine/edge/community/aarch64/proot-static-5.4.0-r2.apk";
            hash = "sha256-aWXALygbTSxG5p8otI65zupEPre8K5ytOvUWOQahhMM=";
          };
        } ''
          mkdir -p x $out/bin; tar -xzf $src -C x 2>/dev/null || true
          cp x/usr/bin/proot.static $out/bin/proot
        '';
        proot-5_5 = bundle "5_5" proot-5_5;
        proot-termux = bundle "termux" proot-termux;
        nix = pkgs.pkgsStatic.nix;
      };
    };
}
