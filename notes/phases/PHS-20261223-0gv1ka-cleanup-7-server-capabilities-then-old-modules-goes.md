---
id: PHS-20261223-0gv1ka
type: phase
schema_version: 1
title: "Cleanup 7: server capabilities, then old_modules goes"
project: PRJ-0001
status: active
since: 1f7c42ced4ffe6eadab79f41d60b29eae97539ad
until: null               # the commit it finished at: yajna phase done
commits: [ad14f83e7fea26d7c7ac192c4040ebd7da339cd5, b685a9c9d02e2e37a7f645f6662bf2122321a312, 35e688d23ed246a6db36d945a58b9ed84de085de, ab8e80124b16a4a87c30a43913081866e50daa56, 292f7e4a4d3429016942fab4458160528b499465, 2e0a975a5b69883d7082f7ebd6fa82e32700c831, f597dddabeeda808891bb983bc13cf37ac8956c0, 3b7b9fc94b68c53a7ed0b67adf86415fd361e0a8, 6116495a4b4a73e33593c7040aed7319d44a2400, a8d21a1b7030c4ffe952861d04597e5d5a8b076b, bc94fa48444c49f783b6927f2d5aafb051625f39, 43bfa0deaa4267a0c0e83130ce82a277ad2380e8, a6dfe55a01694da88684041c746ef91bd3860934, d17a2dd77deaf69445bfdee5d0f82fc6f4b8d6ce, fddec5ac6e4ae4df1ab1c34f2bd36b755e060817, 2a6a343edddaa69a0b6a231a5963bd03d7dcc0f1, bd4036c8c871025f0ac9dc5e0952ef8dfc7d667c, 2baa639babe72105456c72c18a578ac0a749bae4, 68a8f59c557bba4fb2c4b725b3c5ae16702e45a5, 4d8ff1912579b7f9363eda7e94f650a1e179ba3e, 3bf124587ba48eb5c346d47aea1f37b519038a91, 95aafd32ebb185d5dc1bc688cdd8c2c5071e7a93, 5b2ae170c1a8cd295ff4f841652b441545171f86, dc0486330c3187c4cb2eb63b4ad1122392b7bf0f, 9151492b7a9d732176712854cca4502eeeaa80e1, 867f3d9d54038f3706ba7635d6daa0703831bdf5, 762e78d0802bb3a7c1fccba00ac9cf363b591a82, d1e1bb0e476d7671872474394a0db7d4f3dad7eb, db539388649c939555151ee2bc2e63890b0a8b4c, e5fb607928b1d00300f89c07a01a5b1a8a05dda9, bbe7b3d6be92b879f3aa5409801bd1049fdf7519, d868d4aa46cfaf238e7d0df0363eaa8f9a48f03c, e19afdf6c10f9969911fe1c74a3ee1f1537fb01c, 59d77a685e8b2620e72b48ffe7f67ca8d2356bef, ce902ac80d7fb25f372f86be4cb5b9d843916f17, 38c16098728e1ab2f34fcf9ef02afa5b8ad4ec83, f8abbdf6e85f167affd794c336eed275862afb28]
created: 2026-12-23
author: agent:claude-neusis-cleanup
tags: []
---

## Goal
A server like oppy can be configured from the library alone; then `old_modules/` goes. `docs/cleanup-plan.md` §5, phase 7, and appendix C; ADR-0050.
Check: T0, T1, the VM tests; `fleet-diff` equal; the parity table reviewed by Ank.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] The seventeen capabilities of appendix C, each with its decision from Ank where it is marked
- [x] `examples/lab-server`, evaluated by a check
- [x] The parity table against the lab's oppy, as an experiment
- [x] The login to the tailnet at boot holds up nothing on NixOS
- [x] `old_modules/` and `.gitmodules` removed, with Ank's go-ahead

## Notes
Ank's decisions on the items marked in appendix C (2026-12-24, asked with what the lab runs today,
`carpenter-shen-lab/neusis` at ea49d15):
- `containers` lets a member run rootless containers. The system-wide podman socket and libvirt are
  for who also holds `sudo`, as the lab has it now: the `podman` and `libvirtd` groups are as good as
  root. Otherwise than the plan's table (§4.5).
- ZFS: the pools are named and imported without force, with an optional check of the pool's id, as
  karkinos does now; force is an option. oppy and spirit run `zpool import -fa`, so the parity table
  shows this.
- Metrics: exporters scraped by the hub, and each server's journal to a Loki on the hub. No Grafana
  per server.
- Optional ones ported: the server desktop, install images, the offboarding script. Not ported: the
  limits per user (`user-<uid>.slice`) the lab added after the plan was written.

Settled by the lab's present state (D11), without asking: the firewall on, ssh by key only and no
root login, the driver named by its branch, `amd_iommu=on iommu=pt`, ollama on loopback; images by
nixpkgs' `system.build.images` rather than nixos-generators; time zone and locale stay a machine's.

The port list, by where each went:

| Appendix C | Here |
|---|---|
| server-base, admin-sudo | `server`; the commands without a password are an option of it, off unless asked |
| gpu-nvidia | `nvidia` |
| containers-virt | `containers` and `libvirt`, two capabilities with a permission each |
| zfs-storage, disko-layouts | `zfs`, `disk-layout` |
| lab-data-layout, the offboarding script | `shared-data`, with `neusis data check` and `archive` |
| lab-users | the access block and the home bundle of `examples/lab-server` |
| lab-policy | the audit is the access model's; large homes are named weekly by `disk-alert` |
| server-metrics | `metrics`: `exporters`, `journal`, and on the hub `servers` and `logs` |
| ipmi, nfs-exports, ollama | `ipmi`, `nfs`, `ollama` |
| server-networking | `static-network` |
| installer-images | `install-image` |
| desktop-on-server | `server-desktop` |
| server VM test | `vm-server`, `vm-server-metrics`, `vm-install-image` |

- The layout of the shared data was a way to root, in the lab's too: `scratch` can be written by the
  whole group, so a member could put a link in place of a directory and root's `chown` followed it.
  `neusis data` changes only a directory that is already its owner's, or that it just made, and
  `scratch` has the sticky bit. The lab's
  servers still have it: `cslab-setup-directories` in `modules/nixos/cslab-infrastructure.nix`.
- An install image has none of the machine's secrets, where v1's and the lab's had its agenix files,
  which the installer could not open. It joins the tailnet with a key from a disk, or by hand.
- [[EXP-20261224-435dk3]] is the parity table: 24 of 46 groups of values equal, a reason for each
  other. Its first pass found five that were missed.
- Not seen by any test: the GPU driver, InfiniBand and IPMI on real hardware, a disk laid out by
  `disk-layout` (disko's own part), and Sunshine.
- The pre-review raised fifteen threads, most from VM tests of its own: ways for a member to have a
  private directory opened or to stop other services, ollama and the IPMI exporter that did not work,
  journals that everyone on the tailnet could read, guests without a network, setuid programs over NFS,
  a pool in use exported for a slip in its id. Each is fixed, and what a VM can show is in
  `vm-server` or `vm-server-metrics`.
- `ipmi` goes only with `sudo`, as `virt` does: it is as good as root.
- Not taken from the lab's sudo rules: `timestamp_type=global`, by which one password opens sudo for
  every program of that user for a quarter of an hour.
- Not ported, being newer than the list and one machine's: the limits for one user, the check that a
  switch is for this host (`safe-switch`), the mitigation of a kernel hole.

- Ank asked for the limit v1 and the lab have on the login at boot (30 seconds) as well (2026-12-24).
  The journals spoke against a limit: of 16 logins on curiosity four took 58, 60, 179 and 197 seconds
  and succeeded, waiting for the network, and one failed after 421. So the unit is `Type=exec`: it
  counts as started once the script runs, nothing waits for the login, and a slow one is not cut off.
  `vm-tailscale` waits for `multi-user.target` with a login that never ends; before the change it ran
  into its 120 seconds. A login that fails still leaves the unit failed; a switch no longer reports it.
- `old_modules/` went at Ank's word (2026-12-24). Six of its files are not in v1 (the README,
  `flake.nix.bak`, `inputs.nix`, three of `pkgs/rekalam`), and seven encrypted secrets are now in
  history alone: oppy's four, and `ephemeral_tsauthkey`, `tssecret` and `hashedInitialPassword` of
  v1's common ones.
- At the end `fleet-diff main HEAD` has 73 of 78 roots equal: curiosity and ghost001 differ by the
  unit's type, `neusis-test` on three systems by the path it no longer ignores.
