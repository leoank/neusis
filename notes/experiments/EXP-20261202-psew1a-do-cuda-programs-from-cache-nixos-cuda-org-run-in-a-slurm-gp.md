---
id: EXP-20261202-psew1a
type: experiment
schema_version: 1
title: Do CUDA programs from cache.nixos-cuda.org run in a SLURM GPU job on the lab cluster, under nix-user-chroot with the node's driver?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
review: pending
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-pfp5z8, EXP-20261202-paxkzz]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
S8 of [[PHS-20261202-jt9nf7]], GPU half. Flakes run in CPU jobs on the cluster through
nix-user-chroot ([[EXP-20261202-pfp5z8]]). Do CUDA programs from `cache.nixos-cuda.org` (the
same flake as the sparks' GB10 test, [[EXP-20261202-paxkzz]], built for x86_64: PyTorch 2.15,
cuda-samples, saxpy, CUDA 13.5, all cached) run in a GPU job? Inside nix-user-chroot the host's
`/run` cannot gain `/run/opengl-driver/lib`, so the node's driver libraries go on
`LD_LIBRARY_PATH` instead.

## Hypothesis and predictions
H1: with only the node's NVIDIA libraries on `LD_LIBRARY_PATH`, deviceQuery, saxpy and PyTorch
run on an RTX 2080 Ti (capability 7.5, inside nixpkgs' default capabilities; the GTX 1080 Ti
nodes at 6.1 are not, and are avoided). The driver (595 on hex) is new enough for CUDA 13.5.
H2: nothing needs building (dry runs show 0 to build).

## Plan
`notes/runs/RUN-20261202-psewse/run.sh` from rogue: `srun -p gpu --gres=gpu:rtx2080ti:1 -n 1
-c 8 --mem=32G -t 30` running `gpu-job.sh`: dry runs, deviceQuery, saxpy, and a PyTorch
8192x8192 matmul with its rate.

## Success criteria
H1 and H2 hold: the guide for agents can say how to run CUDA flakes in GPU jobs. If not, the
logs name the cause (driver binding, version, capability).

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-psewse]] a GPU job on an RTX 2080 Ti: deviceQuery, saxpy and PyTorch from the CUDA cache under nix-user-chroot (running)

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
