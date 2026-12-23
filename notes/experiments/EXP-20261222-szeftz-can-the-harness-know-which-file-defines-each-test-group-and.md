---
id: EXP-20261222-szeftz
type: experiment
schema_version: 1
title: Can the harness know which file defines each test group, and where does the time of a full nix-unit run go, so that running only the groups related to a change is possible and worth it?
asks: Can the harness know which file defines each test group, and where does the time of a full nix-unit run go, so that running only the groups related to a change is possible and worth it?                # what it asks; with found:, its line in lists
found: "Yes to both: the module system gives each group's defining file, and a run costs under 2 s before its first case, so selecting by location turns a 95 s run into seconds for most changes"
project: PRJ-0001
status: concluded
outcome: positive
influenced_by: []
created: 2026-12-22
author: agent:claude
protocols: []
materials: []
tags: []
review: approved
approval: {by: ank, on: 2026-12-23, in: REV-20261222-rg6ej3}
---

## Question
Ank wants the harness to be able to run only the tests related to a change. nix-unit
cases are values, not derivations, so the derivation comparison of
[[EXP-20261222-qmvy51]] cannot say which of them a change touches. And since every file
under `modules/` is a flake-parts module that any output imports, tracing which files an
evaluation reads would name all of them for every test. What is left is location: a
group belongs to the file that defines it, and with tests beside their sources
(`docs/cleanup-plan.md`, D6) a changed directory names its groups. Two things nobody has
checked decide whether that is worth building: can the harness learn each group's
defining file from the module system, with no naming convention; and how is the time of
a full run spread, in particular how much is a fixed cost every run pays whatever it
selects.

## Hypothesis and predictions
H1: `options.tests.definitionsWithLocations`, read inside the per-system module, gives
for every definition of `tests` the file that made it. If true we expect a map from
each of the roughly 111 groups to one `*.test.nix` path under `modules/tests/`. If false
we expect the same file for all (the harness, or `<unknown-file>`); selection then needs
a convention, such as the group being named after its directory.

H2: the time is in the groups, not in a fixed cost. If true we expect a run of one small
group to take a few seconds, and the buckets (the test tree's top-level directories) to
add up to about the whole run; selecting one bucket then saves most of the time. If
false we expect the one-group run to cost a large share of the whole (the flake and
nixpkgs evaluated before any case), and selection to save little.

H3: a few buckets hold most of the time: the machines' tests, which evaluate whole
systems, are expected to dominate.

## Plan
1. Evaluate the flake's modules with one module added that reads
   `options.tests.definitionsWithLocations` per system and returns file and group names.
2. With nix-unit from the locked nixpkgs, in one process each: the `harness` group
   alone; each bucket of groups (by the top-level directory of the defining file); all
   groups. Record wall time and case counts.

## Success criteria
A group-to-file map with a count of groups whose file is known, and a table of bucket,
groups, cases and seconds, with the one-group floor and the single-process total.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-22, resting on [[RUN-20261222-szef7y]].

H1 holds. `options.tests.definitionsWithLocations`, read inside the per-system module,
names the file behind every definition: all 111 groups map to one `*.test.nix` file
each, and no group is defined in two files. The harness can know where a group lives
without a naming convention, and could name a group after its file.

H2 holds. The `harness` group alone, six cases, takes 1.8 s; that is the cost of
evaluating the flake before the first case. All 474 cases in one process take 95.5 s.
So nearly all of a run is the cases selected, and selecting fewer saves in proportion.

H3 does not hold as predicted. The machines' tests are not where the time is: they take
19 s of the 124 s the buckets sum to. The system modules' tests take 27 s for 13 groups,
the home modules' 20 s for 46, `lib` 19 s for 5 groups, `infra` 13 s for 4, and the one
group of `images` 13 s for three cases. A handful of heavy groups (the OCI image, the
stacks, the lib's builders) cost as much as dozens of light ones.

What it means for the project: running only the groups related to a change is possible
and worth building. A change inside one capability would run a few seconds of tests
instead of a minute and a half. The selection has to be by location, with a rule for
what else a change can reach; it is a help for the inner loop, not a replacement for
the full run. The heavy groups are worth a look of their own: thirteen seconds for
three cases about the OCI image suggests a whole system is evaluated where a few values
are compared.
