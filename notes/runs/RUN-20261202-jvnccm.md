---
id: RUN-20261202-jvnccm
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261202-jvnbcp
protocols: []
status: done              # planned | in_progress | done | aborted
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
script: notes/runs/RUN-20261202-jvnccm/run.sh
commit: ab49030178e4ea27059d15b70061152272e83668
host: rogue
outputs:
  - path: notes/runs/RUN-20261202-jvnccm/probe-lgspark1.txt
    sha256: ae541593f561cf114afe77f0c2c1c50cd83a99e8c89c8e5eced6c7dc8b3b070a
  - path: notes/runs/RUN-20261202-jvnccm/probe-lgspark2.txt
    sha256: 0ad8b21760d5f4e254ab0632f949564c585bc9fc924b2c3118b380c60390a69f
---

## Notes
Driven from rogue over ssh; the probe itself ran as `kumar` on lgspark1 at 2026-12-02 17:15
(second pass, with the installed-program and `/ssd` sections, at ab49030). lgspark2:
`ssh: connect … No route to host`, as on 2026-11-17. Read-only apart from a `mktemp -d`
in each candidate directory, removed again.

What it showed (`probe-lgspark1.txt`):
- `/nix` is the empty `root:root 0755` directory from the 2026-11-09 reset; apt Nix 2.18.1,
  `nix-daemon` active with no socket; `nix-users` has no members.
- `apparmor_restrict_unprivileged_userns = 1`; `unshare -Ur` fails (`uid_map: Operation
  not permitted`). Of the ~90 AppArmor profiles that grant `userns`, only three programs are
  installed: Chrome, NVIDIA AI Workbench and Thunderbird. No Apptainer, Singularity, podman,
  enroot, proot, newuidmap or Charliecloud; no Slurm. `fusermount3` is setuid; `bwrap` is not.
- Local disk: `/` is ext4 on the 3.7 TB NVMe (3.4 TB free). `/ssd` is a `1777` directory on
  that root filesystem with no tmpfiles rule (another user's directory since 2026-09-23);
  `/tmp` is `D … 30d` (aged, and emptied at boot); `/var/tmp` has no rule; `/scratch` is a
  Lustre autofs mount (shared across the cluster).
- cache.nixos.org, nix-community.cachix.org and github.com answer in < 0.1 s;
  cuda-maintainers.cachix.org answers 401.
- NVIDIA GB10, driver 580.178.04, `libcuda` in `/usr/lib/aarch64-linux-gnu`.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [x] probe lgspark1
- [ ] probe lgspark2 (unreachable) 
