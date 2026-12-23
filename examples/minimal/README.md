# A small fleet on neusis

One lab with one NixOS machine and one user, on plain flake-parts. Copy the directory, then:

1. put your user, your machine and its disks in `modules/lab.nix`;
2. `nix flake lock`, and commit the lock;
3. `nix run .#neusis-test` runs the tests, `nixos-rebuild switch --flake .#box` the machine.

`modules/nightly-reboot/` is a capability of the fleet's own, with its test beside it.

There is no lock file here on purpose: neusis's CI evaluates this example with the library at
the commit under test and runs its tests (`.github/scripts/example.sh`).
