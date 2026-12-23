---
id: EXP-20261223-03nxx8
type: experiment
schema_version: 1
title: Does a capability moved from a fleet's flake into the library's leave the fleet's machine the same derivation, and does that depend on the library's nixpkgs following the fleet's?
asks: Does a capability moved from a fleet's flake into the library's leave the fleet's machine the same derivation, and does that depend on the library's nixpkgs following the fleet's?                # what it asks; with found:, its line in lists
found: "Yes when the library's nixpkgs follows the fleet's: machine and package are identical to before the move; on its own pin the package, and so the machine, differ"
project: PRJ-0001
status: concluded
outcome: positive
influenced_by: [EXP-20261222-s1wat4, EXP-20261222-qmvy51]
created: 2026-12-23
author: agent:claude
protocols: []
materials: []
tags: []
review: approved
approval: {by: ank, on: 2026-12-23, in: REV-20261222-rg6ej3}
---

## Question
Section 4.15 of `docs/cleanup-plan.md` says a capability grown in a fleet moves into the
library with one check: the fleet's machines are the same derivations before and after.
The third pre-review of [[REV-20261222-rg6ej3]] (T16) pointed out that no run shows
this, and that it cannot hold unconditionally: a package the capability builds is built
from the fleet's nixpkgs while it lives in the fleet, and from the library's once it
lives there, and the plan lets the two pins differ. Does the move leave the machine
unchanged, and under what condition?

## Hypothesis and predictions
H1: the move leaves the machine unchanged when the library's nixpkgs input follows the
fleet's, and changes it when it does not. If true we expect the toplevel `drvPath` of a
machine that enables the capability to be the same with the capability (a module and a
package it installs, reached through the module's own flake) defined in the fleet and
defined in the library with `inputs.library.inputs.nixpkgs.follows = "nixpkgs"`; and
different without the `follows`, the difference starting at the package. If false in
the first half (different even with `follows`), something else of the defining flake
reaches the machine and the move's check needs an allowance; if false in the second
half (equal without `follows`), the package does not depend on which flake builds it
and the condition is unnecessary.

## Plan
1. The script writes flakes in a temporary directory: a library with the capability, a
   library without it, and three fleets on another nixpkgs: the capability in the fleet;
   the capability in the library, with `follows`; the same without `follows`. Each fleet
   builds one NixOS machine with its own nixpkgs and enables the capability.
2. Evaluate the three machines' toplevel `drvPath` and the package's, and compare.

## Success criteria
Three `drvPath`s for the machine and three for the package, with which are equal.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-23, resting on [[RUN-20261223-03nypn]].

H1 holds in both halves. A capability made of a module and a package it installs,
reached through the defining flake's closure, gave the fleet's machine the same
toplevel derivation whether it was defined in the fleet or in a library whose nixpkgs
input follows the fleet's; the package's derivation was the same too. With the library
on its own nixpkgs pin, the package was a different derivation and so was the machine.
Nothing else of the defining flake reached the machine.

What it means for the project: the move in section 4.15 can be checked by equal
derivations, under a condition the plan must state: the fleet makes the library's
nixpkgs follow its own (and likewise any other input both have). The same condition is
what makes rebelfleet reproduce the fleet as built from neusis in the first place
(phase 8): a package neusis builds is built from neusis's nixpkgs unless the fleet says
otherwise. A side finding for whoever writes such a comparison: two nixpkgs pins can
share bash and stdenvNoCC, so a trivial script is no witness.
