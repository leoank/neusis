---
id: EXP-20261224-g96vxj
type: experiment
schema_version: 1
title: Can one user-level GitHub Actions runner, without root, gate the fleet from spirit, the sparks, curiosity and rogue?
asks: Can one user-level GitHub Actions runner, without root, gate the fleet from spirit, the sparks, curiosity and rogue?                # what it asks; with found:, its line in lists
found: null               # what came of it, written when it is concluded
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-24
author: agent:claude-neusis-cleanup-rebelfleet
protocols: []
materials: []
tags: []
---

## Question
rebelfleet's gates run on our own machines (D12). Ank's choice of 2026-12-24: spirit, the sparks and
curiosity, not ghost001, and rogue while it is awake; and the repository stays on GitHub's Free plan.
Only ghost001, curiosity and rogue have a system of ours, so on spirit and the sparks the runner has to
be a process of ank's or kumar's own, on the sparks inside proot. Does GitHub's runner work there, can
one home module start it on all of them, and are the gates done in acceptable time?

## Hypothesis and predictions
H1: one user-level runner per machine is enough. If it is true we expect (a) the runner and its node to
start on every machine without root, and to reach GitHub; (b) a job there to check a commit out, and to
evaluate and build it with the machine's nix; (c) the runner back by itself after a reboot, under the
supervisor each home has (systemd's user units, dinit on the sparks, launchd); (d) rogue's system built
on rogue, ghost001's and the aarch64 homes on a spark, the x86_64 checks and VM tests on spirit, a whole
run in at most the half hour the hosted runners take; (e) a job for rogue to wait while rogue sleeps,
without holding cslab's and lmb's groups. If it is false we expect proot to stop the runner or a build,
or a queue that grows.

## Plan
1. `probe.sh` on each machine: (a), registering nothing.
2. The module, with a runner registered for rebelfleet on spirit, one spark and rogue: (b), (c).
3. The gates on them: (d), and with rogue asleep: (e).

LMB forbids a user process that listens on a port (`docs/lmb/compute.md`). The runner only opens
connections to GitHub.

## Success criteria
(a) to (e). The times of three runs, beside those of the hosted runners.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
