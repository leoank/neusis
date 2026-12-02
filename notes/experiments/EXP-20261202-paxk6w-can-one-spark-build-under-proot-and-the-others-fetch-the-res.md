---
id: EXP-20261202-paxk6w
type: experiment
schema_version: 1
title: Can one spark build under proot and the others fetch the result from a signed cache on Ceph, or over ssh straight into their stores?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
review: pending
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-p70j2j]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
S7 of [[PHS-20261202-jt9nf7]]: the sparks are to be the build machines, and Ank agreed
(2026-12-02) that sharing a cache, not one store, is how builds move between them: each spark
keeps its own local store, database and GC, and results travel as files. The same flake gives
the same store paths on every spark ([[EXP-20261202-p70j2j]]). Two routes, both without root:
(a) the building spark signs its result into a plain file cache on Ceph (`/cephfs/kumar`, mounted
on every spark), which every spark lists as a substituter; (b) the building spark copies the
result straight into another spark's store over ssh, where the receiving nix runs inside proot
(`ssh-ng://<spark>?remote-program=<wrapper>`). Do both work, and what do they cost?

## Hypothesis and predictions
H1: a path built under proot on lgspark4, copied with `nix copy` into a signed `file://` cache on
CephFS, is fetched by lgspark5 instead of built (its dry run shows nothing to build, only paths
to fetch), arrives with lgspark4's signature, and runs. CephFS copes: a binary cache is two
files per path, not the many small files Ceph struggles with.
H2: `nix copy --to ssh-ng://lgspark5?remote-program=<proot nix daemon --stdio>` from lgspark4
lands the path in lgspark5's store, valid, and it runs. If false, the daemon protocol through
proot or the ssh hop between sparks is the problem, and route (a) is the one to build on.

## Plan
`notes/runs/RUN-20261202-paxmah/run.sh` from rogue: lab-only builds from `lab/flake.nix` (nixpkgs'
hello renamed, so nothing public has it); lgspark4 builds `via-ceph`, signs it with a key kept on
its `/ssd` and copies it to `/cephfs/kumar/nix-cache`; lgspark5 dry-runs, fetches and runs it and
shows its signatures. Then lgspark4 builds `via-ssh` and copies it into lgspark5's store over ssh
(agent forwarded from rogue; lgspark5's host key accepted on first use into the shared
`known_hosts`), and lgspark5 checks and runs it.

## Success criteria
H1 holds: the Ceph cache is how the sparks share builds (and a later rogue-to-spark offload
lands its results the same way). H2 decides whether a direct spark-to-spark copy is available too.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-paxmah]] lgspark4 builds under proot; lgspark5 fetches from a signed cache on Ceph, and receives a second build over ssh (running)

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
