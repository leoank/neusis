---
id: EXP-20261222-er1bxe
type: experiment
schema_version: 1
title: Does the fleet evaluate and pass T0 with every release-pinned input moved to 26.11, and with all of them on unstable, and how much has to change for each?
asks: Does the fleet evaluate and pass T0 with every release-pinned input moved to 26.11, and with all of them on unstable, and how much has to change for each?                # what it asks; with found:, its line in lists
found: both evaluate after a few fixes, three for 26.11, the same three plus one for unstable
project: PRJ-0001
status: concluded
outcome: positive
influenced_by: []
created: 2026-12-22
author: agent:claude
protocols: []
materials: []
tags: [flake, auto-update, nixpkgs]
review: approved
approval: {by: ank, on: 2026-12-23}
---

## Question
nixpkgs, nix-darwin, home-manager, stylix and nixvim name a release branch (26.05). The daily
bump only moves the lock along that branch, so nothing takes the fleet to 26.11, which is out
for all five. Either the bot also moves the branch when a release appears, or the fleet
follows unstable, where there is no branch to move. What does each cost here today?

## Hypothesis and predictions
- H1: on 26.11 every host evaluates with at most a few renamed or removed options.
- H2: on unstable the same things break as on 26.11, three weeks after the release, plus few others.
- H3: T0 fails only where a test pins a value that upstream changed.

## Plan
1. In scratch clones of one commit, move the five inputs to 26.11 and to unstable; keep one on
   26.05 as the baseline.
2. Evaluate rogue, ghost001 and curiosity and run T0 on each. Nothing is built or switched.

## Success criteria
For each variant: which hosts evaluate, which T0 tests fail, and the errors. Builds are out of
scope: an evaluation that passes can still fail to build.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.
- [[RUN-20261222-er8zkx]] the three hosts and T0 on 26.05, 26.11 and unstable: three fixes for 26.11, the same three plus one for unstable
- [[RUN-20261222-fmkq2z]] the 26.11 systems built, after four more fixes, and the bot's move rehearsed on a local remote

## Conclusion
Draft, for ank to approve. H1 and H2 held: 26.11 needs three small config fixes, unstable the
same three plus one from home-manager master. H3 mostly held: one of the four or five failing
tests pins a version, the rest are the same breaks as the evaluations. Neither choice avoids
fixes; stable brings them twice a year, unstable on any day. Evaluating was not
enough: building 26.11 ([[RUN-20261222-fmkq2z]]) found four more breaks, three in curiosity's
kernel. Unstable was not built, and nothing has been booted.
