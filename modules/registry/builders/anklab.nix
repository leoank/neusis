# Curated remote-builder registry.
#
# Each entry is a machine offered as a nix distributed-builds builder,
# with its own capabilities and tuning. Host identity (hostname, system,
# host key) is pulled from the machine defs so there's a single source of
# truth; the builder-specific parameters (maxJobs, speedFactor, feature
# sets) live here because they're per-builder policy, not machine facts.
#
# Consumed by `features/agnostic/build-client.nix`, which turns this list
# into `nix.buildMachines` on each host (excluding the host itself).
#
# `sshUser` must match the build user created by
# `features/agnostic/build-server.nix` on the builder.
{ self, ... }:
let
  m = self.neusis.machines;
in
{
  # Builders every anklab host offers to its peers (build-client drops the
  # entry matching its own hostname).
  flake.neusis.registry.builders.anklab = [
    {
      hostName = "spirit";
      sshUser = "ank";
      # x86_64 only: aarch64-linux builds go to the sparks (then ghost001).
      systems = [ "x86_64-linux" ];
      # Their daemons run `cores = 0` (every build may use all 384
      # threads), so cap concurrency here instead: a dozen jobs keep the
      # box busy without parallel-internal builds fighting each other.
      maxJobs = 12;
      speedFactor = 10;
      supportedFeatures = [
        "big-parallel"
        "benchmark"
        "kvm"
        "nixos-test"
      ];
      mandatoryFeatures = [ ];
      hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJUYYQCN1rhnyZ8HIIy4SgF3wvoapeqiCJRhfusTDFiK";
    }
    {
      hostName = "oppy";
      sshUser = "ank";
      # x86_64 only: aarch64-linux builds go to the sparks (then ghost001).
      systems = [ "x86_64-linux" ];
      # Their daemons run `cores = 0` (every build may use all 384
      # threads), so cap concurrency here instead: a dozen jobs keep the
      # box busy without parallel-internal builds fighting each other.
      maxJobs = 12;
      speedFactor = 10;
      supportedFeatures = [
        "big-parallel"
        "benchmark"
        "kvm"
        "nixos-test"
      ];
      mandatoryFeatures = [ ];
      hostPubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINCW3CZ4r7VhI7+4rC+oOE4n3AMXEy3F2vm8jjHeTClR";
    }
    {
      hostName = m.rogue.hostname;
      sshUser = "nixremote";
      systems = [ m.rogue.system ];
      maxJobs = 8;
      speedFactor = 2;
      supportedFeatures = [
        "big-parallel"
        "benchmark"
      ];
      mandatoryFeatures = [ ];
      hostPubkey = m.rogue.hostPubkey;
    }
    # The LMB sparks (GB10, 20 Arm cores each): the aarch64-linux builders, ahead of ghost001
    # (ADR-0032; curiosity was until then). No root there: kumar's account, its authorized_keys
    # forcing the fleet key to the spark's nix daemon in proot (`neusis.proot-home.buildServer`),
    # reached by sandhi's name on leoank, which root resolves through sandhi's TUN. Offered to
    # rogue only (`clients`, Ank 2026-12-11). No sandbox and ptrace's cost (1.4-2.3x,
    # EXP-20261202-paxkzz), so a lower speedFactor than the bare N1X had.
  ]
  ++ map (name: {
    hostName = "sandhi-${name}.leoank.internal";
    sshUser = "kumar";
    systems = [ m.${name}.system ];
    maxJobs = 6;
    speedFactor = 3;
    supportedFeatures = [
      "big-parallel"
      "benchmark"
    ];
    mandatoryFeatures = [ ];
    hostPubkey = m.${name}.hostPubkey;
    clients = [ m.rogue.hostname ];
  }) [ "lgspark1" "lgspark3" "lgspark4" "lgspark5" ]
  ++ [
    # ghost001 (OCI A1, 4 OCPUs): offered mainly to exercise the builder
    # stack on a NixOS host; low priority and two slots so real work still
    # lands on the sparks. Reached over the tailnet.
    {
      hostName = m.ghost001.hostname;
      sshUser = "nixremote";
      systems = [ m.ghost001.system ];
      maxJobs = 2;
      speedFactor = 1;
      supportedFeatures = [ "benchmark" ];
      mandatoryFeatures = [ ];
      hostPubkey = m.ghost001.hostPubkey;
    }
  ];
}
