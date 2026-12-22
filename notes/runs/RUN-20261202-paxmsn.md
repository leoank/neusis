---
id: RUN-20261202-paxmsn
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261202-paxkzz
protocols: []
status: done                 # planned | in_progress | done | aborted
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
script: notes/runs/RUN-20261202-paxmsn/run.sh
commit: 53fdcba56d70e1a0bb9e83879eb24f8ee9b38373
host: rogue
outputs:
  - path: notes/runs/RUN-20261202-paxmsn/out/results.tsv
    sha256: df0c087a5decca8a165101cfd4cd46394580e94004ccc810bc29065b99468619
  - path: notes/runs/RUN-20261202-paxmsn/out/nvidia-smi.txt
    sha256: e8e567b373d6c64cb9844477590020024eb964949e94ac3f9055446a166e9e6f
asks: 'lgspark4: proot costs 2.3x on configure, 1.4x on make -j20'
found: a nix build from source works; saxpy and PyTorch (18.6 TFLOP/s) run on the GB10 from the CUDA cache
---

## Notes
2026-12-02, ~20:30-23:30 on lgspark4 (NVIDIA GB10, driver 580.178.04, capability 12.1), in the
proot-termux store from S6; results in `out/` (`results.tsv`, the logs).

| step | native | proot-termux | ratio |
|---|---|---|---|
| GNU hello: `./configure` + `make -j20` (many short processes) | 7 s | 16 s | 2.3x |
| zstd: `make -j20` (compile-bound) | 5 s | 7 s | 1.4x |

| step | result | seconds |
|---|---|---|
| `nix build --rebuild` of nixpkgs' zstd under proot | built; nix then rejects it: "may not be deterministic", the output differs from cache.nixos.org's (the build ran without a sandbox) | 27 |
| dry runs: cuda-samples / saxpy / torch | 0 / 0 / 2 to build (the two are Python env wrappers); 2.5 GiB / 0.9 GiB / 5.8 GiB to fetch | |
| fetch cuda-samples from cache.nixos-cuda.org | ok, but **6926 s** for 2.5 GiB (~0.4 MB/s) | 6926 |
| deviceQuery | not run: cuda-samples 13 keeps it at `1_Utilities/deviceQuery/deviceQuery`, not on `bin/` (the same as on the cluster, RUN-20261202-psewse); `remote.sh` is left as it ran | 0 |
| saxpy | ok, "Max error: 0.000000" | 1 |
| fetch torch | ok, 5.8 GiB in **157 s** (~37 MB/s) | 157 |
| PyTorch 2.15 (CUDA 13.5) | sees "NVIDIA GB10 (12, 1)"; 8192x8192 matmul x20 in 1.18 s, **18.6 TFLOP/s** | 3 |
| store at the end | 12 GB | |

The two fetches from the same cache differ 90-fold in speed; the log has no timestamps, so
whether one slow NAR, the cache's load at that hour or the network is to blame is not known.
PyTorch warned that numpy is missing from the env (the flake's torch env has none); harmless here.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [x] compile overhead and CUDA on lgspark4
