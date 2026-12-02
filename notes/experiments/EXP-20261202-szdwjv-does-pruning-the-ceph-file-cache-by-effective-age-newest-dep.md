---
id: EXP-20261202-szdwjv
type: experiment
schema_version: 1
title: Does pruning the Ceph file cache by effective age (newest dependent) keep it closed under references, so consumers still fetch everything that remains?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
review: pending
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-rabxdn]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
S7a of [[PHS-20261202-jt9nf7]]. The Ceph file cache (ADR-0025) has no GC, and
[[EXP-20261202-rabxdn]] H3 showed that deleting one narinfo makes consumers rebuild everything
that refers to it. Pruning by plain age would be worse: base paths (glibc) are pushed first and
never again (`nix copy` skips what is there), so they are always the oldest, and deleting them
takes every dependent along. `scripts/nix-file-cache-prune.py` therefore prunes by *effective
age*: a path's age is that of the newest narinfo among itself and everything in the cache that
depends on it; narinfos with dangling references are deleted until none remain; unnamed NARs go
only when older than a grace period. Does it keep the cache usable?

## Hypothesis and predictions
H1: with glibc's closure aged 30 days but `hello-lab` (which needs it) 1 day old, a prune at 7
days keeps all of hello-lab's closure; `top` and `dep` (both 30 days) go together; `big1` (30
days) goes, `big2` (1 day) stays. If false, the effective-age rule is wrong or mtimes on Ceph do
not behave.
H2: `top2` (1 day) whose reference `dep2` was deleted by hand goes too (dangling repair).
H3: an unnamed NAR aged 30 days is deleted, one made a minute ago is kept.
H4: after `--apply`, a second dry run deletes nothing, `nix store verify --all` on the cache
passes, and lgspark5 fetches `hello-lab` and `big2` from Ceph with nothing built.

## Plan
`notes/runs/RUN-20261202-szer23/run.sh` from rogue: on lgspark4 under proot-termux, build the
salted lab flake (`lab/`: hello-lab, dep, top, dep2, top2, big1, big2) and push each whole
closure (plain `nix copy`, ADR-0025) to the scratch cache `/cephfs2/kumar/nix-cache-prunetest`
(on `/cephfs2`, as the policy asks); set narinfo mtimes with `touch -d`; delete `dep2`'s narinfo;
plant two unnamed NARs (copies of `big1`'s NAR under new names, one aged 30 days); run the
script dry, then `--apply`, then dry again; `nix store verify --all`; fetch on lgspark5. The
scratch cache is removed at the end.

## Success criteria
H1-H4 hold: the script goes into the guide as the way to prune, with the age policy Ank picks.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-szer23]] a staged cache with known ages on lgspark4, pruned dry, applied, re-checked, fetched from on lgspark5 (planned)

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
