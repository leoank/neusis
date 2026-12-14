# The LMB DGX Sparks (aarch64, no root): neusis manages only ank's home there, a standalone
# home-manager home per spark behind a swapped $HOME in proot (ADR-0028, docs/lmb/compute.md).
# Listed in the registry's `homes`, so they get `ank@<spark>` and no system. `hostPubkey` is the
# spark's ssh host key, for the record: it is root-only, so home secrets go to a user key of
# each spark instead (users/ank/hosts/lgspark.nix).
{ self, ... }:
let
  spark = hostPubkey: {
    system = "aarch64-linux";
    inherit hostPubkey;
    userRegistries = [ self.neusis.registry.users.anklab ];
  };
in
{
  flake.neusis.machines = {
    lgspark1 = spark "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGBSyxFsFR8Zig+5QuCoGk00IWUkIoB8BOTWboQQ1LSA";
    lgspark3 = spark "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIAOk2qUTWKJSeM2CjnLeRS95hdD7tXB9ZED7+Wg8JYeI";
    lgspark4 = spark "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM/ti7Nb9eyAK/qCN0J1eavIoPKqwCsRP9Np1JqyF9LT";
    lgspark5 = spark "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIKcIIHs35R1uUv74XZvUgJ0irBvPhHhVEZviSnMzHpEj";
  };
}
