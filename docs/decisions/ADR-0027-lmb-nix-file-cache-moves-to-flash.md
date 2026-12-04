# ADR-0027: The LMB Nix file cache moves from Ceph to /flash

Status: proposed (the choice is Ank's, 2026-12-04; this text awaits his review)
Date: 2026-12-04
Supersedes: the cache location in ADR-0025 (`/cephfs2/kumar/nix-cache`); the rest of ADR-0025
stands.

## Context
ADR-0025 put the signed file cache that the sparks and the SLURM jobs share on Ceph. On
2026-12-04 Scientific Computing made a directory for kumar on `/flash`, an SSD-backed NFS export
meant for workloads with hundreds of thousands of files, which Ceph handles badly; it is backed
up, unlike `/scratch`. EXP-20261204-eh53pk compared the two for the cache:
- `/flash` is the same export at `/net/flash/flash/kumar` on lgspark1, 4 and 5, on hex and on a
  cluster cpu node (autofs).
- Fetching a closure that another spark had just pushed, into an empty store, took 3.2-3.4 s
  from `/flash` against 11.8-12.6 s from Ceph (0.86 GB, 93 paths) and 16 against 36 s (7.7 GB,
  PyTorch and CUDA). Narinfo lookups took about 1.5 ms against 230 ms; a 1 GiB read 1050
  against 198 MB/s. Pushing took the same time on both.

## Decision
- The cache is `/net/flash/flash/kumar/nix-cache`. The 266 paths of the Ceph cache were copied
  with their modification times (the prune's ages), verified (`nix store verify --all`, no
  errors), and the Ceph copy removed.
- `docs/lmb/spark-nix.sh`, `docs/lmb/nix-job.sbatch` (and their copies in
  `/cephfs/kumar/nix-tools/templates/`) and lgspark5's prune crontab use the new path. The key,
  the whole-closure pushes and the effective-age pruning are unchanged.

## Consequences
- A job or spark fetching what another just pushed gets it 2-4x faster.
- Every push and prune goes into `/flash`'s backups; the cache is a few GB, regenerable.
- `du` on `/flash` under-reports right after writes (it showed 1 MB for a 0.86 GB cache), so it
  cannot check the cache's size then; count narinfos or ask Scientific Computing for the quota.
- The cache now depends on `/flash`'s autofs mount as it did on Ceph's: where it is missing, nix
  warns and falls back to the public caches. Under a writable parent a mistyped path still
  becomes an empty cache.
- Not measured: a fetch long after the push, when Ceph may hold up better.
