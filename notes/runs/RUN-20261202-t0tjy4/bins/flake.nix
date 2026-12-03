{
  # atticd and atticadm runnable without /nix (EXP-20261202-t0spmm): the binaries with the
  # glibc/libgcc they load in lib/, the interpreter fixed to ${prefix}/lib, where run.sh copies
  # the bundle (the RUN-20261202-jxehjd recipe). The client links nix and runs inside proot or
  # nix-user-chroot instead, from nixpkgs' attic-client.
  description = "attic server bundle for the LMB machines";
  inputs.nixpkgs.url = "github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010";
  outputs = { nixpkgs, ... }:
    let
      prefix = "/ssd/kumar/attic";
      bundle = system:
        let pkgs = nixpkgs.legacyPackages.${system}; in
        pkgs.runCommand "attic-server-bundle" { nativeBuildInputs = [ pkgs.patchelf pkgs.glibc.bin ]; } ''
          mkdir -p $out/bin $out/lib
          for b in atticd atticadm; do
            cp ${pkgs.attic-server}/bin/$b $out/bin/$b; chmod u+w $out/bin/$b
            for l in $(ldd $out/bin/$b | grep -oE '/nix/store/[^ ]+'); do cp -Ln "$l" $out/lib/ 2>/dev/null || true; done
          done
          chmod u+w $out/lib/*
          for b in atticd atticadm; do
            interp=$(basename $(patchelf --print-interpreter $out/bin/$b))
            patchelf --set-interpreter ${prefix}/lib/$interp --set-rpath ${prefix}/lib $out/bin/$b
          done
        '';
    in {
      packages.aarch64-linux.attic-server = bundle "aarch64-linux";
      packages.x86_64-linux.attic-server = bundle "x86_64-linux";
    };
}
