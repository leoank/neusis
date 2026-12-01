# libfprint at upstream master, which lists Goodix 27c6:6090 in goodixmoc (libfprint work
# item 783; nixpkgs' 1.94.10 does not), with its example programs installed for
# EXP-20261201-gn4g57. Build: nix build --impure -f libfprint-master.nix
# The nixpkgs patches only add device IDs to 1.94.10, so they are dropped.
{
  pkgs ? (builtins.getFlake "nixpkgs").legacyPackages.${builtins.currentSystem},
}:
pkgs.libfprint.overrideAttrs (old: {
  version = "1.94.10-unstable-2026-11-19";
  src = pkgs.fetchFromGitLab {
    domain = "gitlab.freedesktop.org";
    owner = "libfprint";
    repo = "libfprint";
    rev = "0d4cdd5f15760ba2eee89a4d3af7ff0eb1dc8a57";
    hash = "sha256-7plndLfAVT1F0ATi7w5n51PI+JVipAuSTo6JDb9JAig=";
  };
  patches = [ ];
  doCheck = false;
  # clear-storage is left out on purpose: it wipes the sensor, Windows Hello's prints too.
  postInstall = (old.postInstall or "") + ''
    install -Dm755 -t $out/libexec/libfprint-examples \
      examples/enroll examples/verify examples/identify examples/manage-prints
  '';
})
