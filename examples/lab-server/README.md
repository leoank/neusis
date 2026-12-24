# A lab's shared GPU server on neusis

One server that a lab computes on, made of the library's capabilities alone: six data disks in
ZFS with the lab's shared directories on them, GPUs, containers, an NFS export to a second server,
metrics for a hub, and four people in three roles, one of whom has left.

- `modules/site.nix`: what is particular to the machine and its place. All made up; put yours in.
- `modules/lab.nix`: the people and what each role may do.
- `modules/server.nix`: what the server runs. A server of the same kind changes little here.
- `modules/server.test.nix`: what must stay true of it.

Then `nix flake lock`, `nix run .#neusis-test`, and to install it, build its own installer:
`nix build .#nixosConfigurations.server.config.system.build.installImages.iso-installer`.

On the server, `neusis data check` compares the shared directories with the configuration.

There is no lock file here on purpose: neusis's CI evaluates this example with the library at
the commit under test and runs its tests (`.github/scripts/example.sh`).
