---
id: EXP-20261210-139qnt
type: experiment
schema_version: 1
title: Can the T0 nix-unit suite run in parallel shards to cut its wall time, and which test groups dominate it?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-10
author: agent:claude
review: pending
protocols: []
materials: []
tags: [testing, performance]
---

## Question

T0 (`nix run .#neusis-test`, 428 tests in 105 groups) takes about 3 minutes on rogue
(182.7 s wall, 131.7 s user, 7.5 GB peak RSS on 2026-12-10, one core busy): nix-unit
evaluates every test in one evaluator, one at a time. Which groups take the time, and does
splitting the groups across K nix-unit processes run in parallel cut the wall time enough to
pay for each process re-evaluating the shared parts (nixpkgs, the machine configs) and
holding its own memory?

## Hypothesis and predictions

H1: a few groups that evaluate whole machines or homes (rogue, ghost001, curiosity, the
registry and home-manager checks) dominate, and shards balanced by measured group cost bring
the wall time down to well under half at K=4, with the summed peak memory under 20 GB.

- If H1 holds: the profile shows most of the time in a handful of groups, and K=4 runs in
  under ~80 s with every test still passing.
- If it does not: per-process overhead (instantiating nixpkgs and the machine configs again
  in every shard) eats the gain, so K=2..4 save little, or memory grows past what rogue can
  spare beside other work.

## Plan

1. Profile: one full run with each nix-unit result line stamped with the elapsed time;
   a group's cost is the time from the previous result to its last one.
2. Shard: assign groups to K shards greedily by that cost (longest first), run the K shards
   as separate nix-unit processes in parallel, for K = 1, 2, 3, 4; record wall time, each
   shard's peak RSS, and that all 428 tests ran and passed.
3. Compare with the single-process baseline and decide whether `neusis-test` should shard.

## Success criteria

Sharding is worth adopting if some K runs the whole suite at least 2x faster than the
single-process run, with all 428 tests passing, and summed peak RSS under 20 GB.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.

- [[RUN-20261210-13ef57]] the time spreads over many groups; 3 parallel shards ran the suite in 60.9 s against 175.2 s (2.9x), all 428 passing, 8.7 GB summed; 4 shards slowed each other (71.8 s)
- [[RUN-20261210-13ef57]] compute run, not yet described

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.

*Draft by agent:claude, for Ank's review.* Sharding pays: on rogue three parallel nix-unit
processes ran the suite in 60.9 s instead of 175.2 s (2.9x), every test passing, with 8.7 GB
summed peak memory against 6.7 GB for one process. The success criteria (at least 2x, all
428 passing, under 20 GB) are met at K=2 and K=3. H1 was half right: the speedup came as
predicted, but the time is not concentrated in a few groups (the ten largest are about 56 %),
and four shards were slower than three because the processes slowed each other. So
`neusis-test` should run three shards by default, split round-robin over the groups in
attribute order (about 70 s predicted, 2.5x) so no cost table has to be kept, with the count
overridable for other machines and CI.
