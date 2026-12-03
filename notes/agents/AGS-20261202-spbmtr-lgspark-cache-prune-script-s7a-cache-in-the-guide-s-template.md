---
id: AGS-20261202-spbmtr
type: agent_session
schema_version: 1
title: "lgspark: cache prune script (S7a), cache in the guide's templates (S7b), attic on a spark or submit host within LMB policy, network speed tests"
model: ""
harness: claude-code
session_id: dd19f2b9-9049-468a-90f4-cca36fb4e07c
host: rogue
started: 2026-12-02T23:23+00:00
finished: null
created_entities: [EXP-20261202-sq8s2g, RUN-20261202-sq9s5x, EXP-20261202-szdwjv, RUN-20261202-szer23, EXP-20261202-t0spmm, RUN-20261202-t0tjy4, EXP-20261203-07bzhm, RUN-20261203-07czmr]
edited_entities: [PHS-20261202-jt9nf7]
outcome: pending          # done | failed | aborted | pending
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
---

## Task
Ank asked (2026-12-02) for S7a (a prune script for the Ceph cache) and S7b (the cache in the
guide's templates), to explore attic on a spark or on hex/hal/max within Scientific Computing's
policy (a spark first if allowed), and to measure the lab network.

## What happened
- Policy: the SC pages forbid nothing like a user server; hex/hal have an 8-core fair use; data
  belongs on `/cephfs2`. So attic went on a spark (lgspark5).
- Network ([[EXP-20261202-sq8s2g]]): LAN at line rate to a spark from everywhere; public cache
  downloads a lottery, not tied to a host; Ceph 30-50 MB/s per stream; lgspark1 at 5 Gbit/s.
- Prune ([[EXP-20261202-szdwjv]]): effective age keeps the file cache closed under references.
- Attic ([[EXP-20261202-t0spmm]]): works without root, skips 116 of 117 CUDA paths, but drops our
  signatures (R8 of ADR-0014 answered) and serves ~20 MB/s per chunked path (attempts 2-4 ruled
  out chunk size and compression).
- Templates ([[EXP-20261203-07bzhm]]): `docs/lmb/spark-nix.sh`, `nix-job.sbatch`; the cache moved
  to `/cephfs2/kumar/nix-cache`; a second job got its shell from Ceph.
- Script slips, each kept as an attempt: iperf3's man output joined its path; the node name read
  from an error line.
