# ADR-0025: The LMB machines share builds through a signed file cache on Ceph, each keeping its own store

Status: proposed (the choice is Ank's, 2026-12-02; this text awaits his review)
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
- Builds move through one signed file cache on Ceph, `/cephfs/kumar/nix-cache`, listed as a
  substituter before cache.nixos.org (and cache.nixos-cuda.org) on every spark and in every job.
- Pushes are `nix copy` of the whole closure, signed with `lmb-cache-1`, whose secret half sits
  in `~/.config/nix/` (0600) in the shared home, so sparks and jobs can push alike. A file cache
  refuses a path whose references it lacks, so upstream paths cannot be left out
  (EXP-20261202-rabxdn, H1).
- Concurrent pushes are allowed (EXP-20261202-rabxdn, H2).
- Pruning removes whole closures: a narinfo goes only with every narinfo that refers to it, then
  NARs no narinfo names and older than a day are swept (H3).
- `nix copy` over ssh stays available for sending a result to one particular spark.

## Consequences
- Nothing to run or keep up; the cache works wherever Ceph is mounted, and only there.
- Ceph holds a mirror of the upstream paths the lab uses, beside its own builds: small for
  ordinary closures, several GB per nixpkgs bump for CUDA/PyTorch ones, against kumar's Ceph
  quota. A prune script is needed and is not written yet.
- Anyone who can read the shared home as kumar (or root on any client) can sign for the cache.
- The `file://` path must be exact: under a writable parent, nix creates an empty cache at a
  mistyped path (H5).
- If machines outside the lab (CI, laptops) need these builds, or the mirror outgrows the quota,
  a server that skips upstream paths and deduplicates (attic) becomes worth running, fed from
  this cache.
