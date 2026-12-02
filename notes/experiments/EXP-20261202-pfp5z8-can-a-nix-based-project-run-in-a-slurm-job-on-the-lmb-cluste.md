---
id: EXP-20261202-pfp5z8
type: experiment
schema_version: 1
title: Can a Nix-based project run in a SLURM job on the LMB cluster's nodes, and with what (user namespaces, proot, a store on the node's /ssd, the Ceph cache)?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
review: pending
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-jvnbcp, EXP-20261202-paxk6w]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
Ank (2026-12-02): can a Nix-based project run on the lab's SLURM cluster? Per the scientific
computing pages, jobs are submitted from hex, hal or max; the nodes (130 CPU nodes, GPU nodes
with RTX 2080 Ti to 5090 and A100) are x86_64, "configured in the same way as" hex and hal, have
a local `/ssd` (1-7 TB), and see the shared filesystems; a user must enable SLURM once through
the lab's user dashboard; ssh to a node is only allowed while one's job runs there. What does a
node offer an unprivileged job for Nix: user namespaces (which would allow nix-user-chroot at
native speed), Apptainer, proot, a local `/ssd`, the network to the caches, and the Ceph cache
the sparks share ([[EXP-20261202-paxk6w]])?

## Hypothesis and predictions
H1: the submit hosts and nodes run a different OS from the sparks (the docs' prompts say
`bash-4.2`, i.e. an older RHEL-like system) and, unlike Ubuntu's AppArmor, do not restrict
unprivileged user namespaces. If true, nix-user-chroot binding a store on the node's `/ssd`
to `/nix` gives a real `/nix/store` with no ptrace cost; if false, proot (x86_64 build) is the
fallback, as on the sparks.
H2: SLURM may not yet accept kumar's jobs (the dashboard step). If so, the node probe waits.
H3: nodes reach cache.nixos.org, and `/cephfs` and `/ssd` are there in a job.

## Plan
1. `notes/runs/RUN-20261202-pfp5j1/run.sh` from rogue: a read-only probe of hex, hal and max
   (OS, user namespaces and a mount inside one, Apptainer/proot/nix, storage, network, GPUs),
   kumar's SLURM association, and one tiny job (`srun -p cpu -c 1 -t 2 --mem=1G`) running the
   same probe on a node. Addresses and the internal domain are stripped from the outputs.
2. Depending on H1: a second run builds and runs a small flake in a job, with the store on the
   node's `/ssd` and the Ceph cache as a substituter.

## Success criteria
H1-H3 answered from the probes, and a way to run a flake in a job named (or the blocker).

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-pfp5j1]] read-only probe of hex, hal and max, kumar's SLURM association, and one 1-CPU 2-minute job probing a node (running)
- [[RUN-20261202-pgkws3]] a SLURM job on a cpu node: nix-user-chroot over a store on the node's /ssd, sandbox on; hello, the Python dev shell and a from-source rebuild (running)

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
