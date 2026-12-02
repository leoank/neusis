---
id: EXP-20261202-paxkzz
type: experiment
schema_version: 1
title: Under proot-termux on a spark, how much slower is a heavy compile, and do CUDA programs (deviceQuery, saxpy, PyTorch) run on the GB10 from cache.nixos-cuda.org?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-jvnbjz, EXP-20261202-p70j2j]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
S1b and S5 of [[PHS-20261202-jt9nf7]]. proot-termux runs dev shells and home-manager on every
spark ([[EXP-20261202-jvnbjz]], [[EXP-20261202-p70j2j]]), and the sparks are to be the build
machines (S7). Two things decide whether it is fit for that work: how much ptrace slows a heavy
build, and whether CUDA works, the reason the sparks exist (NVIDIA GB10, driver 580). nixpkgs'
CUDA binaries are now served by `cache.nixos-cuda.org` (key from the NixOS wiki); the old
cuda-maintainers cachix answers 401. For nixos-unstable `c555305` (CUDA 13.5) it holds
PyTorch 2.15, cuda-samples and saxpy, and nixpkgs' default capabilities include 12.1, the GB10's.

## Hypothesis and predictions
H1: ptrace costs most where many short processes start (a `configure` script) and little in a
compile-bound `make -j20`. We expect `configure`+`make` of GNU hello 2-5x slower under proot
than native, zstd's parallel build within 1.5x, with the same host gcc in both.
H2: a nix build from source under proot (`--rebuild` of nixpkgs' zstd) succeeds.
H3: with only the host's driver libraries bound at `/run/opengl-driver/lib`, CUDA programs from
the cache run on the GB10 under proot: deviceQuery names the GB10 with capability 12.1, saxpy
runs, and PyTorch sees the GPU and runs a matmul at a rate in line with the GB10. If false, the
logs say whether it is the driver binding, a CUDA/driver version mismatch, or ptrace.
H4: none of the three needs building: the dry runs show 0 to build.

## Plan
`notes/runs/RUN-20261202-paxmsn/run.sh` from rogue, on lgspark4 (reusing its proot-termux store
from S6): times GNU hello (`./configure && make -j20`) and zstd (`make -j20`) natively and under
proot with the host's gcc; `nix build --rebuild` of nixpkgs' zstd under proot; dry runs, then
deviceQuery, saxpy and a PyTorch 8192x8192 matmul from `cuda/flake.nix` (nixos-unstable with
`allowUnfree` and `cudaSupport`, as the CUDA cache builds), with `cache.nixos-cuda.org` added
as a substituter.

## Success criteria
H2 and H3 hold, and the overhead is measured. If proot's cost for builds is large, S7 needs a
different builder (or the admin request gains a reason); if CUDA fails, the logs name the cause.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-paxmsn]] lgspark4: proot costs 2.3x on configure, 1.4x on make -j20; a nix build from source works; saxpy and PyTorch (18.6 TFLOP/s) run on the GB10 from the CUDA cache

## Conclusion
Draft (agent, 2026-12-02), for Ank to approve. Builds and CUDA work under proot-termux on a
spark, at a cost that does not rule the sparks out as build machines.

H1 holds, at the low end of the prediction: GNU hello's configure-heavy build took 2.3x as long
under proot (16 s vs 7 s), zstd's parallel compile 1.4x (7 s vs 5 s), with the host's gcc in
both. ptrace taxes process starts and system calls, not compiling.

H2 holds: nixpkgs' zstd built from source under proot. `--rebuild` then reported it "may not be
deterministic", since the output differs from cache.nixos.org's; built without a sandbox (none
exists without user namespaces), a spark's builds are not bit-identical to Hydra's. Harmless
for sharing them through our own signed cache (ADR-0025), but a spark's build is never a
check of reproducibility.

H3 holds with deviceQuery untested: binding only the driver's libraries at
`/run/opengl-driver/lib` was enough. saxpy ran correctly, and PyTorch 2.15 (CUDA 13.5, on driver
580) found the GB10 at capability 12.1 and ran an 8192x8192 matmul at 18.6 TFLOP/s. deviceQuery
did not run only because cuda-samples 13 keeps it under `1_Utilities/`, not because of CUDA.

H4 holds as on the cluster: nothing but the two Python env wrappers was built; everything else
came from cache.nixos-cuda.org. Downloads from it were erratic: 2.5 GiB took almost two hours
while 5.8 GiB took under three minutes, cause unknown. Fetching a CUDA closure once onto a spark
and then into the Ceph cache spares the other machines that wait.
