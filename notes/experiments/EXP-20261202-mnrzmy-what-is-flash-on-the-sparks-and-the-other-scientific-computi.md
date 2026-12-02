---
id: EXP-20261202-mnrzmy
type: experiment
schema_version: 1
title: What is /flash on the sparks and the other scientific computing machines, and can it hold a Nix store, its database and caches?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
review: pending
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-jvnbcp, EXP-20261202-k46pnt]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
Ank has a 200 GB quota on `/flash`, fast flash storage on lgspark1 and the other scientific
computing machines, and wants it used. Where the store and its state live is the choice the
phase rests on ([[PHS-20261202-jt9nf7]]): so far `/ssd` (local to each spark, not on every
machine, [[EXP-20261202-jvnbcp]]), and S3 builds its closures for `/ssd/kumar/nix/store`
([[EXP-20261202-k46pnt]]). What filesystem is `/flash`: one shared by all machines or local
to each, with the same path everywhere? Does it give what Nix needs (hardlinks, symlinks,
read-only directories, epoch mtimes, case sensitivity, POSIX and flock locks, SQLite in WAL
mode), how fast is it for many small files against `/ssd` and the NFS home, and how is the
quota enforced?

## Hypothesis and predictions
H1: `/flash` is a network filesystem shared by all the machines (a parallel or NFS-style
filesystem on flash), at the same path everywhere. If true, a marker written on one host is
seen on every other, and a store at `/flash/kumar/nix/store` would have one path, and one
content, on every machine; then one store could serve every spark of an architecture, but its
SQLite database would be shared across hosts, the case the report's §7 warns about. If false
(local to each host), it is a faster or larger `/ssd` with the same path on every machine.
H2: it supports what the store needs: hardlinks, symlinks, enforced read-only directories,
epoch mtimes, case sensitivity, locks. A network filesystem may lack `flock` or make SQLite's
WAL unusable (`journal_mode` falls back, or commits are slow).
H3: for many small files it is much faster than the NFS home and slower than local `/ssd`.

## Plan
1. `notes/runs/RUN-20261202-mns01z/run.sh` from rogue: on lgspark1, lgspark4, lgspark5, hex
   and hal, record the mount, quota tools, the POSIX and lock features above, SQLite in WAL
   and rollback mode (200 commits), and the time to write, read and remove 5000 small files and
   to write 1 GiB, on `/flash`, `/ssd` and the NFS home. Every host writes a marker; the list
   of markers seen afterwards tells whether `/flash` is shared. All probe directories are
   removed at the end.
2. Decide where the store, its state and the fetcher caches live; if `/flash` is shared,
   a follow-up tests two hosts using one store at once.

## Success criteria
Each hypothesis is answered for every reachable host. The result names a store location
for the next runs of S1 and S3 (and whether S3's closures must be rebuilt for a new store
dir).

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-mns01z]] `/flash` on five machines: mount, sharing, POSIX features, locks, SQLite, small-file speed against `/ssd` and the NFS home (running)

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
