---
id: EXP-20261202-jvnbcp
type: experiment
schema_version: 1
title: What does lgspark1 offer an unprivileged user to put a Nix store at /nix/store, and where can a persistent local store live?
project: PRJ-0001
status: concluded           # planned | active | paused | concluded | abandoned
review: pending
outcome: positive            # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
lgspark1 (Ubuntu 24.04, aarch64 DGX Spark) gives us no root, and AppArmor blocks
unprivileged user namespaces (`kernel.apparmor_restrict_unprivileged_userns = 1`, report of
2026-10-30 in `scratch/lgspark1-nix-report`). The binary cache needs the store's logical
path to be `/nix/store`. Without user namespaces that leaves a setuid helper (Apptainer /
Singularity), ptrace (proot), an admin change (`/nix` owned by us, an AppArmor profile that
grants `userns`), or giving up `/nix/store` for a store dir of our own with our own cache.
Which of these does the host actually offer, and is there a persistent, local (not NFS),
user-writable directory, at the same path on every spark, to hold a store? The answer picks
which of the phase's store experiments ([[PHS-20261202-jt9nf7]]) are worth running.

## Hypothesis and predictions
H1: no setuid container runtime is installed. If true, `apptainer`/`singularity` are absent
or installed without a setuid starter (`allow setuid = no`), and only proot and a custom
store dir remain without the admin. If false, Apptainer with `--bind <local>:/nix` gives a
real `/nix/store` at native speed, and gets its own experiment.
H2: a persistent local directory exists. We expect `/var/tmp` (local ext4, world-writable,
but aged by systemd-tmpfiles) and perhaps a `/scratch`-like NVMe mount; `/tmp` is cleaned at
boot. If only aged directories exist, a store there needs its access times kept fresh or an
admin-made directory.
H3: AppArmor profiles that grant `userns` attach only to root-owned paths (`/opt/...`,
`/usr/...`), so none is usable without root. (Using one through `aa-exec` or similar would
evade the site's control and is out of scope; we only record what exists, as input for an
admin request.)
H4: `/nix` is still the empty root-owned directory left by the 2026-11-09 reset, and the
apt daemon has no socket.

## Plan
1. `notes/runs/RUN-20261202-jvnccm/run.sh` from the repo root on rogue: ssh to lgspark1
   and lgspark2 and run a read-only probe (namespaces, AppArmor profiles with `userns`,
   setuid helpers and Apptainer config, filesystems and writable local directories,
   tmpfiles rules, reachability of the caches, GPU driver libraries). One output file per host.
2. Record the run, then decide which of proot ([[EXP-20261202-jvnbjz]]), Apptainer and a
   custom store dir to run, and where their stores live.

## Success criteria
The probe completes on lgspark1 and every hypothesis can be marked true or false from its
output. lgspark2 is a bonus: it was unreachable on 2026-11-17.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-jvnccm]] read-only probe of lgspark1 over ssh: no setuid container runtime, no usable userns profile, `/ssd` a persistent local `1777` directory; lgspark2 unreachable

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.

All four hypotheses held ([[RUN-20261202-jvnccm]]):
- H1: no Apptainer or Singularity (nor podman, enroot, Charliecloud), so S2 of
  [[PHS-20261202-jt9nf7]] is dropped.
- H2: `/ssd` is the persistent local directory: `1777` on the root ext4 NVMe, no tmpfiles
  rule, already used for scratch by another lab member. `/tmp` is aged after 30 days and
  emptied at boot; `/scratch` is Lustre and shared, so it carries the same database risk as
  NFS. Stores in the next experiments live under `/ssd/kumar`. Whether `/ssd` exists on the
  other sparks is open: lgspark2 is still unreachable.
- H3: the only installed programs that AppArmor lets create user namespaces are Chrome,
  NVIDIA AI Workbench and Thunderbird. None is a sanctioned way to get a mount namespace for
  Nix, so without the admin the options are proot ([[EXP-20261202-jvnbjz]]) and a store dir
  of our own (S3).
- H4: `/nix` is the empty `root:root` directory from 2026-11-09; the apt daemon runs with no
  socket.

Also: cuda-maintainers.cachix.org now answers 401, so the CUDA cache for S5 has to be found
again (or built on curiosity).
