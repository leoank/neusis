---
id: RUN-20261202-psewse
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261202-psew1a
protocols: []
status: done              # planned | in_progress | done | aborted
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
script: notes/runs/RUN-20261202-psewse/run.sh
commit: 3e990538e982a6b27f0ebc6f455514a276c347f0
host: rogue
outputs:
  - path: notes/runs/RUN-20261202-psewse/out/results.tsv
    sha256: 745abab97eb65929cb3289e4bdafe6a99d4c7a1ee481e9c41bfc206f102069cb
  - path: notes/runs/RUN-20261202-psewse/out/node.txt
    sha256: 4b962a01f076de6fc5e182dd3cc245f89d346d074c1189c64f09369c5dbdaab5
  - path: notes/runs/RUN-20261202-psewse/out/torch-cuda.log
    sha256: c1a1bfae2ad14c81ac31320a2a069fc83ad7eac05383bd31f1319797581e6747
  - path: notes/runs/RUN-20261202-psewse/out/saxpy.log
    sha256: 28c0ee7f419347586f3ff2855c04073463c7751ebd344ba18ecf5d41da25e196
asks: 'a GPU job on an RTX 2080 Ti: saxpy and PyTorch (12.5 TFLOP/s matmul) from the CUDA cache run under nix-user-chroot'
found: null
---

## Notes
Job 6915505 on fmg27 (gpu partition, `--gres=gpu:rtx2080ti:1`, 8 CPUs), 2026-12-02 ~21:00, at
9b3ba22. NVIDIA GeForce RTX 2080 Ti, driver 595.80 (CUDA 13.2), capability 7.5; 65 driver
libraries linked into `$SLURM_TMPDIR/nvidia-driver` and put on `LD_LIBRARY_PATH`.
- Dry runs: cuda-samples and saxpy 0 to build; torch 2 (the Python env wrapper and the
  shell env, trivial), everything else fetched from cache.nixos-cuda.org and cache.nixos.org.
- **saxpy**: ok, "Max error: 0.000000"; runtime 13.5 on a 13.2 driver (CUDA 13.x minor-version
  compatibility).
- **PyTorch 2.15**: `cuda 13.5 available True`, `NVIDIA GeForce RTX 2080 Ti (7, 5)`, 8192x8192
  matmul x20 in 1.76 s = 12.5 TFLOP/s (the card's FP32 peak is about 13.4).
- deviceQuery failed only by name: cuda-samples 13 keeps it at
  `1_Utilities/deviceQuery/deviceQuery`, not on `bin/`; `gpu-job.sh` now calls it there (after
  this run).
- Store at the end: 8.6 GB, fetched within the job.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [x] RTX 2080 Ti job 
