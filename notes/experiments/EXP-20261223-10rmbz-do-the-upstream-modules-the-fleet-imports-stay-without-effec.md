---
id: EXP-20261223-10rmbz
type: experiment
schema_version: 1
title: Do the upstream modules the fleet imports stay without effect when they are all imported together, beside the neusis modules that configure them?
asks: Do the upstream modules the fleet imports stay without effect when they are all imported together, beside the neusis modules that configure them?                # what it asks; with found:, its line in lists
found: "Yes: with every neusis module of its class, all of them together leave the bare NixOS and darwin fixtures and a home on either platform the same derivation"
project: PRJ-0001
status: concluded
outcome: positive
influenced_by: [EXP-20261222-r735pr, EXP-20261222-s1w9ks]
created: 2026-12-23
author: agent:claude-neusis-cleanup
protocols: []
materials: []
tags: []
review: approved
approval: {by: ank, on: 2026-12-23, in: REV-20261223-10m2d7}
---

## Question
[[EXP-20261222-r735pr]] and [[EXP-20261222-s1w9ks]] imported the modules one at a time, or the
neusis ones without the upstream ones. The builders are to import all of them on every
machine (ADR-0041). Does any of them react to another being there: an upstream module that
tests `options ? x`, or a neusis module that finds the option it configures and defines it?

## Hypothesis and predictions
H1: a machine or home of the bare fixture with the whole set imported and nothing enabled is
the same root derivation as the bare one, for NixOS, darwin, and a home on either platform. If
false the derivation differs, and leaving each module out in turn names the one that reacts;
that one stays an import by name (plan §6).

These lines are the plan's (`docs/cleanup-plan.md` §6), but the page was filled in after the
run had printed its result, not before.

## Plan
One evaluation per class: the bare fixture's root `drvPath` against the fixture's with every
module of the set; on a difference, once more per module without it. Left out on purpose:
agenix-rekey and the neusis `secrets` modules (they travel together, plan §4.3), mac-app-util
(known to change a home) and the tools exported beside their umbrellas (declared twice).

## Success criteria
Per class, the number of modules imported together and INERT, or the names that react.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude-neusis-cleanup, 2026-12-23, resting on [[RUN-20261223-10rnd5]].

H1 holds. 22 modules together on NixOS, 17 on darwin and 22 in a home on each platform leave
the root derivation as it is. The builders can import the default sets whole, with the
upstream modules the neusis ones sit on, and no module has to stay an import by name beyond
those the plan already left out.
