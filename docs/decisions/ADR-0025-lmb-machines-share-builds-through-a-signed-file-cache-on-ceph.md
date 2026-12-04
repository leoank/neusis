# ADR-0025: The LMB machines share builds through a signed file cache on Ceph, each keeping its own store

Status: proposed (the choice is Ank's, 2026-12-02; this text awaits his review); the cache's location is superseded by ADR-0027 (`/flash`, 2026-12-04)
Date: 2026-12-02

## Context
The lab's sparks (aarch64, Nix in proot-termux) and the SLURM cluster (x86_64, Nix in
nix-user-chroot inside a job) run Nix without root (PHS-20261202-jt9nf7, guide
`docs/lmb/compute.md`). The sparks are to become the build machines; their results must reach
the other sparks and the jobs. One store shared by all of them over NFS, Ceph or `/flash` was
ruled out: GC on one host cannot see another's processes, and the SQLite database is not safe
across hosts. Tested (EXP-20261202-paxk6w): a signed `file://` cache on Ceph, and `nix copy`
over ssh into another spark's proot store; both work. A cache server (attic, ADR-0014) is not
running, and the lab machines cannot reach the tailnet anyway.

## Decision
- Every lab machine keeps its own local store (a spark's `/ssd`, a job's `$SLURM_TMPDIR`).
- Builds move through one signed file cache on Ceph, `/cephfs2/kumar/nix-cache` (Scientific
  Computing asks for `/cephfs2` over the full `/cephfs`), listed as a substituter before
  cache.nixos.org and cache.nixos-cuda.org on every spark and in every job; the templates in
  `docs/lmb/` (`spark-nix.sh`, `nix-job.sbatch`) set this up and push (EXP-20261203-07bzhm).
- Pushes are `nix copy` of the whole closure, signed with `lmb-cache-1`, whose secret half sits
  in `~/.config/nix/` (0600) in the shared home, so sparks and jobs can push alike. A file cache
  refuses a path whose references it lacks, so upstream paths cannot be left out
  (EXP-20261202-rabxdn, H1).
- Concurrent pushes are allowed (EXP-20261202-rabxdn, H2).
- Pruning is by effective age, the newest push among a path and everything in the cache that
  needs it, with `scripts/nix-file-cache-prune.py` (EXP-20261202-szdwjv); pushes touch their
  closure's narinfos so what is in use stays. Dangling references are repaired, and NARs no
  narinfo names are swept after a day.
- `nix copy` over ssh stays available for sending a result to one particular spark.

## Consequences
- Nothing to run or keep up; the cache works wherever Ceph is mounted, and only there.
- Ceph holds a mirror of the upstream paths the lab uses, beside its own builds: small for
  ordinary closures, several GB per nixpkgs bump for CUDA/PyTorch ones, against kumar's Ceph
  quota. That mirror is also a gain: downloads from the public caches are a lottery inside
  the lab (0.2-2 MB/s on one download, 55-309 MB/s on another, EXP-20261202-sq8s2g), Ceph is a steady 30-50 MB/s.
- The prune runs from kumar's crontab on lgspark5 on the 1st and 15th of each month at 04:00,
  deleting what nothing has needed for 30 days (Ank, 2026-12-03: every two weeks), logging to
  `/ssd/kumar/nix-cache-prune.log` there.
- Quota is no concern (20 TB and 10 million files by default; 97 GB used), but Ceph handles
  more than 100k files in one directory badly, and the cache keeps one narinfo per path in its
  top directory and one NAR per path in `nar/`: the prune keeps it far below that.
- Anyone who can read the shared home as kumar (or root on any client) can sign for the cache;
  Ank keeps the key there all the same (2026-12-03), so jobs can push.
- The `file://` path must be exact: under a writable parent, nix creates an empty cache at a
  mistyped path (H5).
- Attic, tested on a spark (EXP-20261202-t0spmm), would skip upstream paths (116 of the
  PyTorch env's 117) and collect its own garbage, but it replaces our signatures with its key,
  serves a chunked NAR at about 20 MB/s, and must be kept running and restarted by hand or cron.
  It becomes worth it if the mirror outgrows the quota or machines outside the lab need these
  builds.
