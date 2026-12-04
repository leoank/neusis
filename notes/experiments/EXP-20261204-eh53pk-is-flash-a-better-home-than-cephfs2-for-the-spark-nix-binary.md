---
id: EXP-20261204-eh53pk
type: experiment
schema_version: 1
title: "Is /flash a better home than /cephfs2 for the spark Nix binary cache: reachable everywhere the cache is used, and faster to push to and fetch from?"
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-mnrzmy, EXP-20261202-rabxdn, EXP-20261202-sq8s2g]
created: 2026-12-04
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
The signed file cache the sparks share lives on `/cephfs2/kumar/nix-cache` (ADR-0025). Ceph
gave 27-51 MB/s per stream ([[EXP-20261202-sq8s2g]]), and SciComp says it handles directories
with very many files badly. On 2026-12-04 SciComp made `/net/flash/flash/kumar` on `/flash`,
an NFS export on flash storage meant for workloads with hundreds of thousands of files, and
backed up. Should the cache move there? It must be reachable wherever the cache is used (the
sparks, hex, the cluster's nodes), and pushing and fetching must be faster than from Ceph.
This replaces [[EXP-20261202-mnrzmy]]'s store question for the cache. Stores stay on each
spark's `/ssd` and are never shared (ADR-0025).

## Hypothesis and predictions
- H1 `/flash` is the same export, at `/net/flash/flash/kumar`, on lgspark1, 4 and 5, on hex,
  and on a cluster cpu node. If true, a marker written on lgspark4 appears everywhere. If
  false, the cache cannot serve the cluster's jobs from there.
- H2 Fetching a closure from a file cache on `/flash` into an empty store on another spark is
  at least 1.5x faster than from `/cephfs2`, and pushing is faster too. If false, the times
  are within noise (proot and zstd dominate, not the filesystem).
- H3 Metadata is much faster on `/flash`: listing a closure's narinfos (`nix path-info -r`
  against the cache), and writing, reading and removing 5000 small files.

## Plan
1. `notes/runs/RUN-20261204-eh74n3/run.sh` from rogue:
   - test caches `/net/flash/flash/kumar/nix-cache-exp` and `/cephfs2/kumar/nix-cache-exp`,
     never the real cache;
   - pushes from lgspark4: a Python closure (0.86 GB, 93 paths) twice, in alternating order,
     and a PyTorch/CUDA closure (7.7 GB, 117 paths) once;
   - fetches on lgspark5 (`nix copy --from`) into an empty proot store per fetch;
   - plus raw 1 GiB write/read and 5000 small files on both filesystems, and the reachability
     markers.
2. Every test directory is removed at the end.

## Success criteria
- Move the cache if H1 holds and H2 does too: fetch at least 1.5x faster, push no slower.
- Keep it on Ceph if `/flash` is missing anywhere the cache is used, or if the times are within
  noise.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261204-eh74n3]] pushes and fetches against test caches on `/flash` and `/cephfs2`, raw and small-file speed, reachability (2026-12-04): `/flash` reachable from the sparks, hex and a cluster job; fetch 3.6x (0.86 GB) and 2.3x (7.7 GB) faster than from Ceph, push the same; narinfo lookups about 150x faster

## Conclusion
Draft (agent), awaiting review.

H1 holds: a file written on lgspark4 is visible at `/net/flash/flash/kumar` on lgspark1,
lgspark5, hex and a cluster cpu node. H2 holds: fetching into an empty store on another spark
took 3.2-3.4 s from `/flash` against 11.8-12.6 s from Ceph for a 0.86 GB closure (3.6x), and
16 s against 36 s for 7.7 GB of PyTorch and CUDA (2.3x). Pushing took the same time on both.
H3 holds for what a fetch does: reading files another host has just written, with narinfo lookups at
about 1.5 ms against 230 ms. It does not hold for small files one host writes and reads itself,
where Ceph is faster.

By the success criteria, the cache should move to `/flash`. That changes ADR-0025's location (a new ADR
superseding that part) and the paths in `docs/lmb/spark-nix.sh`, `nix-job.sbatch`,
`compute.md` and lgspark5's prune crontab. Two caveats: `/flash` is backed up, so cache churn
goes into its backups, and `du` there under-reports right after writes. Untested: a fetch long
after the push (Ceph may be faster when no other client holds the files).
