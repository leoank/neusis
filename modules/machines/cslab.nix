# The Carpenter–Shen lab's servers (x86_64 NixOS): their systems are the lab's
# (github:carpenter-shen-lab/neusis), which makes ank's account and keys there; neusis manages
# only ank's home, a standalone home-manager home per server, switched by hand with
# `home-manager switch --flake .#ank@<host>` (carpenter-shen-lab/neusis#9 stops the lab's
# system rebuilds from making one). Listed in the registry's `homes`, so they get `ank@<host>`
# and no system. `hostPubkey` is each server's ssh host key, as the lab's secrets/secrets.nix
# has it, for the record.
{ self, ... }:
let
  server = hostPubkey: {
    system = "x86_64-linux";
    inherit hostPubkey;
    userRegistries = [ self.neusis.registry.users.anklab ];
  };
in
{
  flake.neusis.machines = {
    oppy = server "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINCW3CZ4r7VhI7+4rC+oOE4n3AMXEy3F2vm8jjHeTClR";
    spirit = server "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIJUYYQCN1rhnyZ8HIIy4SgF3wvoapeqiCJRhfusTDFiK";
    karkinos = server "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAINidmZsZlAone6QTsgkeRHzk3GsIMxCXI0RL53aRDMce";
  };
}
