# lmb: the LMB's DGX Sparks (aarch64, no root). Only ank's home is managed there, a standalone
# home-manager home per spark behind a swapped $HOME in proot (ADR-0028, docs/lmb/compute.md).
# `hostPubkey` is the spark's ssh host key: it is root-only, so home secrets go to a user key of
# each spark instead (fleet/users/ank/hosts/lgspark.nix).
#
# The sparks (GB10, 20 Arm cores each) are the aarch64-linux builders, ahead of ghost001
# (ADR-0032). kumar's account, its authorized_keys forcing the fleet key to the spark's nix daemon
# in proot (`neusis.proot-home.buildServer`), reached by sandhi's name on leoank, which root
# resolves through sandhi's TUN. Offered to rogue only (Ank, 2026-12-11). No sandbox and
# ptrace's cost (1.4-2.3x, EXP-20261202-paxkzz), so a lower speedFactor than the bare N1X had.
{ lib, ... }:
let
  spark = name: hostPubkey: {
    system = "aarch64-linux";
    manage = "homes";
    inherit hostPubkey;
    builder = {
      hostName = "sandhi-${name}.leoank.internal";
      sshUser = "kumar";
      maxJobs = 6;
      speedFactor = 3;
      supportedFeatures = [
        "big-parallel"
        "benchmark"
      ];
      clients = [ "rogue" ];
      order = 4;
    };
  };
in
{
  flake.neusis.labs.lmb = lib.recursiveUpdate (import ../_ank.nix { inherit lib; }) {
    machines = lib.mapAttrs spark {
      lgspark1 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGBSyxFsFR8Zig+5QuCoGk00IWUkIoB8BOTWboQQ1LSA";
      lgspark3 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAOk2qUTWKJSeM2CjnLeRS95hdD7tXB9ZED7+Wg8JYeI";
      lgspark4 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM/ti7Nb9eyAK/qCN0J1eavIoPKqwCsRP9Np1JqyF9LT";
      lgspark5 = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKcIIHs35R1uUv74XZvUgJ0irBvPhHhVEZviSnMzHpEj";
    };
  };
}
