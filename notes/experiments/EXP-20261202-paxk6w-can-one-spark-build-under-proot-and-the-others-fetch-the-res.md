---
id: EXP-20261202-paxk6w
type: experiment
schema_version: 1
title: Can one spark build under proot and the others fetch the result from a signed cache on Ceph, or over ssh straight into their stores?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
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
- [[RUN-20261202-paxmah]] lgspark4 builds under proot; lgspark5 fetches from a signed cache on Ceph, and receives a second build over ssh: both routes work (ssh after two script fixes: daemon-trust-override, signing)

## Conclusion
Draft (agent, 2026-12-02), for Ank to approve. Both hypotheses hold, without root, with each
spark keeping its own store.

H1 holds: a path built under proot on lgspark4 and copied into a signed `file://` cache on Ceph
was fetched by lgspark5 instead of built (nothing to build, one path of 75 KiB to fetch), arrived
with lgspark4's `spark-cache-1` signature and ran. But `nix copy` pushed the whole runtime
closure, not just the lab path: glibc, libgcc, libidn2 and libunistring too (5 narinfos and 5
NARs, 11 MB), all of which cache.nixos.org serves (corrected 2026-12-02; an earlier draft said
only what upstream lacks lands on Ceph). Pushing only the missing paths is tested in
[[EXP-20261202-rabxdn]].

H2 holds too: `nix copy --to ssh-ng://<spark>?remote-program=<wrapper>` lands a path in another
spark's store, where the wrapper runs `nix daemon --stdio --force-trusted` inside proot. It
needs `daemon-trust-override` among the experimental features, and the path must carry a
signature the receiver trusts; nothing about proot or the daemon protocol got in the way.

What this means for the choice (Ank chose the Ceph cache as default, 2026-12-02): the Ceph cache is the default way builds move,
since every spark and every SLURM job reads Ceph and nothing needs to be up but the filesystem;
the ssh copy is for pushing a result to one particular spark without going through Ceph (and is
how a remote-builder setup would hand results back). Both rest on one signing key, which here
sat on lgspark4's `/ssd` only; a real setup keeps it in one place and gives the public key to
every consumer. Not tested: concurrent writers to the Ceph cache, GC of the cache, and a SLURM
job reading it.
