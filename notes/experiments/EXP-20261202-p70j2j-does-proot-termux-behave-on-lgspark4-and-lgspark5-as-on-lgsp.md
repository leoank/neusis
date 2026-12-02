---
id: EXP-20261202-p70j2j
type: experiment
schema_version: 1
title: Does proot-termux behave on lgspark4 and lgspark5 as on lgspark1, and do the same flakes give the same store paths there?
project: PRJ-0001
status: concluded           # planned | active | paused | concluded | abandoned
review: pending
outcome: positive            # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-jvnbjz]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
S6 of [[PHS-20261202-jt9nf7]]. On lgspark1, proot-termux with a store on `/ssd` passed all
six tests ([[EXP-20261202-jvnbjz]]). The sparks are to become the build machines (S7), so the
approach has to hold on every spark, not one. lgspark4 and lgspark5 became reachable on
2026-12-02 (lgspark2 is down); unlike lgspark1 they have no `/nix` at all. Does proot-termux
pass the same tests there, at similar times, and do the same flakes give the same store paths
as on lgspark1 (so one spark's builds are valid on another)?

## Hypothesis and predictions
H1: the sparks are configured alike (same Ubuntu, kernel, AppArmor restriction), so all six
tests pass on both, in times within a factor of two of lgspark1's.
H2: the home-manager generation and the Python env have the same store paths on all three
sparks. If not, something host-specific leaks into the evaluation, and sharing builds between
sparks (S7) would need it found first.

## Plan
`notes/runs/RUN-20261202-p70j5h/run.sh` from rogue: runs RUN-20261202-jxehjd's `run.sh termux`
unchanged against lgspark4 and lgspark5 at once (fresh store in
`/ssd/kumar/proot-exp/store-termux` on each), then compares the home-manager generation path
and the Python env with lgspark1's run.

## Success criteria
H1 and H2 hold: proot-termux is the approach for every spark, and S7 can move builds between
them. A failure names the host difference to chase.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-p70j5h]] proot-termux passes all six tests on lgspark4 and lgspark5, with the same store paths as lgspark1

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.

Both hypotheses held ([[RUN-20261202-p70j5h]]). proot-termux with a local store on `/ssd`
passes all six tests on lgspark4 and lgspark5 as on lgspark1, and the times that measure
work rather than downloads are the same on all three (home-manager generation 20 s, `hello`
rebuilt from source 28 s). The same flakes give the same store paths on every spark (the
home-manager generation and the Python env match), so whatever one spark builds is valid on
the others: S7 can move builds between sparks with `nix copy` or a shared cache. For the
project: proot-termux is the approach for every spark, not one. lgspark2 is still down.
