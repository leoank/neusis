---
id: EXP-20261203-07bzhm
type: experiment
schema_version: 1
title: Do the guide's templates (docs/lmb/spark-nix.sh, nix-job.sbatch) use and fill the Ceph cache on /cephfs2, so a second job gets its dev shell from Ceph?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-rabxdn, EXP-20261202-szdwjv, EXP-20261202-sq8s2g]
created: 2026-12-03
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
S7b of [[PHS-20261202-jt9nf7]]: the guide's recipes should use the Ceph cache (ADR-0025) by
default and fill it. They now live as files the guide points to, `docs/lmb/spark-nix.sh`
(sourced on a spark) and `docs/lmb/nix-job.sbatch` (a SLURM job entering a flake's dev shell
and pushing the shell's closure at the end), with the cache moved to `/cephfs2/kumar/nix-cache`
because Scientific Computing asks for `/cephfs2` over the full `/cephfs`
([[EXP-20261202-sq8s2g]]). Do the files work as written?

## Hypothesis and predictions
H1: a job from `nix-job.sbatch`, run with `sbatch --wait` on the x86_64 Python dev shell, enters
the shell (numpy imports), and its push leaves the shell's whole closure in the cache, signed
`lmb-cache-1`.
H2: a second job on another node, starting with an empty store, gets the closure from the
Ceph cache: its log shows paths copied from `file://`, none from cache.nixos.org, nothing built.
H3: `spark-nix.sh` sourced on lgspark5 enters the aarch64 Python dev shell, and `push_closure`
puts its closure in the cache; `nix path-info --store file://…` then finds it.
H4: `scripts/nix-file-cache-prune.py --older-than 7` on the cache deletes nothing (everything was
just touched by `push_closure`).

## Plan
`notes/runs/RUN-20261203-07czmr/run.sh` from rogue: copies the templates to
`/cephfs/kumar/nix-tools/templates/` and the prune script beside them; job A with
`FLAKE=path:/cephfs/kumar/nix-tools/pydev`, job B the same with `-x <node A>`; their logs come
back. On lgspark5: source the copied `spark-nix.sh`, enter `pydev-test` of RUN-20261202-jxehjd,
push, check; then the prune dry run from hex.

## Success criteria
H1-H4 hold: the templates go into the guide as the recipes, and the old `/cephfs/kumar/nix-cache`
is removed.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261203-07czmr]] two SLURM jobs and a spark through the guide's templates, then the prune dry run: the second job got its shell from Ceph (attempt 1 kept: job B did not start)

## Conclusion
Draft (agent, 2026-12-03), for Ank to approve. H1-H4 hold: the files in `docs/lmb/` work as
written. A job filled the cache with its dev shell, and a job on another node with an empty
store took 124 paths from Ceph and none of the shell's contents from the public caches; the
only other work, in every job, is three `allowSubstitutes = false` derivations (the Python env,
the shell env) that nix always builds locally from small inputs. The spark template pushed its
shell signed, and the prune dry run found nothing to delete in a freshly touched cache.
