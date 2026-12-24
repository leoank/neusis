---
id: PHS-20261223-0gv1ka
type: phase
schema_version: 1
title: "Cleanup 7: server capabilities, then old_modules goes"
project: PRJ-0001
status: active
since: 1f7c42ced4ffe6eadab79f41d60b29eae97539ad
until: null               # the commit it finished at: yajna phase done
commits: []               # its work besides commits that change this page: yajna phase claim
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
- [ ] The seventeen capabilities of appendix C, each with its decision from Ank where it is marked
- [ ] `examples/lab-server`, evaluated by a check
- [ ] The parity table against the lab's oppy, as an experiment
- [ ] `old_modules/` and `.gitmodules` removed, with Ank's go-ahead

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
