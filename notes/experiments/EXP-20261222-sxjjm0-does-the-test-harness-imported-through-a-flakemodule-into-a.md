---
id: EXP-20261222-sxjjm0
type: experiment
schema_version: 1
title: Does the test harness, imported through a flakeModule into a consumer's flake, run a test the consumer wrote and tell whether the consumer's own modules are inert?
asks: Does the test harness, imported through a flakeModule into a consumer's flake, run a test the consumer wrote and tell whether the consumer's own modules are inert?                # what it asks; with found:, its line in lists
found: "Yes: a consumer that imports the harness runs its own nix-unit case on its own nixpkgs, and the inert case passes for an enable-gated module and fails for one that acts on import"
project: PRJ-0001
status: concluded
outcome: positive
influenced_by: [EXP-20261222-s1wat4, EXP-20261222-r735pr]
created: 2026-12-22
author: agent:claude
protocols: []
materials: []
tags: []
review: approved
approval: {by: ank, on: 2026-12-23, in: REV-20261222-rg6ej3}
---

## Question
Ank asked whether a capability can be developed in a fleet repo first and upstreamed
into neusis, and asked for the three things that make it work to be added to
`docs/cleanup-plan.md`. The first is that a fleet tests its own modules the way the
library does: nix-unit cases written beside the module, evaluated on the library's
fixtures, and the "nothing happens until enabled" check applied to the modules the
fleet adds. Today the harness is not in any flakeModule, and it evaluates with neusis's
own flake. Can it be handed to a consumer by the pattern [[EXP-20261222-s1wat4]] showed
for the builders?

## Hypothesis and predictions
H1: a harness defined as `import ./_harness.nix { library = self; }` and imported by a
consumer gives the consumer a `perSystem.tests` option, evaluators built on the
consumer's nixpkgs with the library's fixtures, and an inert case over the modules the
consumer lists. If true we expect nix-unit, run on the consumer's `tests.<system>`, to
pass a case the consumer wrote for its own module and the inert case, and to report the
consumer's nixpkgs release, not the library's. And with a consumer module that acts on
import, we expect the inert case, and only it, to fail. If false we expect an
evaluation error (the per-system option or the transposition not reaching the
consumer), the library's nixpkgs used, or an inert case that passes for a module that
acts on import; the plan then has consumers carry a harness of their own.

## Plan
1. The script writes three flakes in a temporary directory: `lib` (a fixture base, and a
   harness flakeModule taking the library's flake: the `tests` option and its
   transposition, `evalNixos`, an `inert` case over a list option the consumer fills),
   `good` (a consumer on another nixpkgs with an enable-gated module, a case for it, the
   module listed for the inert case), and `bad` (the same with a module that writes a
   file in `/etc` when merely imported).
2. Run nix-unit from the fleet's locked inputs on `good` and on `bad`; record passes and
   failures by case.

## Success criteria
`good`: every case passes, among them one asserting the consumer's release. `bad`: the
inert case fails and the others pass.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-22, resting on [[RUN-20261222-sxjk5j]].

H1 holds. A harness written as `import ./_harness.nix { library = self; }` and imported
by a consumer on another nixpkgs gave the consumer the `tests` option and its
transposition, an evaluator on the library's fixture, and an inert case over the
modules the consumer lists. nix-unit on the consumer passed three cases: the consumer's
own, for its own module; the inert case; and one asserting the release is the
consumer's (27.05, the library's being 26.11). With the consumer's module changed to
write a file when merely imported, the inert case failed and the other two passed.

What it means for the project: a fleet can test a capability it grows the way the
library tests its own, and "nothing happens until enabled" is checked for whatever the
fleet adds to every machine, with no test written for it. That is what makes developing
a capability in a fleet and moving it into neusis a move of a directory with its tests.
Not shown: the real harness's darwin and home-manager evaluators and its sharding in a
consumer (the same mechanism), and the builders' specialArgs, which the plan drops.
