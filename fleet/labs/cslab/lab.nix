# cslab: the Carpenter–Shen lab's servers (x86_64 NixOS). Their systems are the lab's
# (github:carpenter-shen-lab/neusis), which makes ank's account and keys there; only ank's home is
# managed here, a standalone home-manager home per server (carpenter-shen-lab/neusis#9 stops the
# lab's system rebuilds from making one). `hostPubkey` is each server's ssh host key, as the lab's
# secrets/secrets.nix has it. spirit and oppy build for ank's machines.
{ lib, ... }:
let
  server = hostPubkey: {
    system = "x86_64-linux";
    manage = "homes";
    inherit hostPubkey;
  };
  builder = order: {
    sshUser = "ank";
    # x86_64 only: aarch64-linux builds go to the sparks (then ghost001).
    #
    # Their daemons run `cores = 0` (every build may use all 384 threads), so cap concurrency
    # here instead: a dozen jobs keep the box busy without parallel-internal builds fighting
    # each other.
    maxJobs = 12;
    speedFactor = 10;
    supportedFeatures = [
      "big-parallel"
      "benchmark"
      "kvm"
      "nixos-test"
    ];
    inherit order;
  };
in
{
  flake.neusis.labs.cslab = lib.recursiveUpdate (import ../_ank.nix { inherit lib; }) {
    machines = {
      oppy =
        server "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINCW3CZ4r7VhI7+4rC+oOE4n3AMXEy3F2vm8jjHeTClR"
        // {
          builder = builder 2;
        };
      spirit =
        server "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJUYYQCN1rhnyZ8HIIy4SgF3wvoapeqiCJRhfusTDFiK"
        // {
          builder = builder 1;
        };
      karkinos = server "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINidmZsZlAone6QTsgkeRHzk3GsIMxCXI0RL53aRDMce";
    };
  };
}
