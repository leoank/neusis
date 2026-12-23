---
id: EXP-20261222-s1wat4
type: experiment
schema_version: 1
title: Does a flakeModule that takes the library's flake as an argument build a consumer's machine from the consumer's nixpkgs and the library's modules, with a library module importing its upstream module by class?
asks: Does a flakeModule that takes the library's flake as an argument build a consumer's machine from the consumer's nixpkgs and the library's modules, with a library module importing its upstream module by class?                # what it asks; with found:, its line in lists
found: "Yes: with the library's flake passed to its flakeModule, the consumer's machine uses the consumer's nixpkgs and gets the library's modules and their upstream module with no input of its own"
project: PRJ-0001
status: concluded
outcome: positive
influenced_by: [EXP-20261222-qkqyyn]
created: 2026-12-22
author: agent:claude
protocols: []
materials: []
tags: []
review: approved
approval: {by: ank, on: 2026-12-23, in: REV-20261222-rg6ej3}
---

## Question
The plan (4.8) rests the consumer story on one pattern: `flakeModules.default` is built
from files that take the library's flake as an argument, so that inside a consumer's
flake the library's own modules and upstream inputs come from the library, and nixpkgs
comes from the consumer. Today's flakeModule does not do this and both examples fail to
evaluate. The whole split into neusis and rebelfleet depends on the pattern, and it has
not been tried here, nor together with a library module that imports its upstream
module by `_class` ([[EXP-20261222-qkqyyn]]).

## Hypothesis and predictions
H1: the pattern works as described. If true we expect, for a consumer flake pinned to a
different nixpkgs than the library: its machine evaluates to a toplevel derivation; the
nixpkgs the machine is built from is the consumer's, not the library's; the option
declared by the upstream module (comin's `services.comin`) exists in the machine, coming
from the library's lock though the consumer declares no comin input; and a value the
library module reads through its own closure (a package of the library's flake) is the
library's. If false we expect one of: an evaluation error about a missing input in the
consumer, the library's nixpkgs used, or infinite recursion; the plan then needs the
consumer to declare and pass every upstream input.

## Plan
1. The script writes two flakes in a temporary directory. `lib`: flake-parts, inputs
   nixpkgs (the fleet's locked nixpkgs), comin; exports `nixosModules.probe` (reads
   `_class`, imports comin's module for that class, takes a package from its own flake)
   and `flakeModules.default = import ./_build.nix { library = self; }`, a builder that
   makes `nixosConfigurations.box` from the consumer's `inputs.nixpkgs` and the
   library's `nixosModules.probe`. `consumer`: flake-parts, inputs `lib` (by path) and
   nixpkgs set to the fleet's locked nixpkgs-unstable, imports `lib.flakeModules.default`.
2. Evaluate in the consumer: the toplevel `drvPath`, `pkgs.path`, whether
   `options.services.comin` exists, and the package the probe exposes. Evaluate the same
   machine in `lib` itself (it imports its own flakeModule) for comparison.

## Success criteria
A table of the four observations for consumer and library. H1 holds only if the
consumer's machine uses the consumer's nixpkgs path and has comin's option without a
comin input of its own.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-22, resting on [[RUN-20261222-s1wb8d]].

H1 holds. A flakeModule defined as `import ./_build.nix { library = self; }`, imported
by a consumer pinned to another nixpkgs, built the consumer's machine from the
consumer's nixpkgs (release 27.05; the library's own machine, from the same builder,
26.11). The machine has `services.comin`, declared by the module the library's
`nixosModules.probe` imports for its class from the library's own inputs; the consumer's
flake has no `comin` input. A value the library module reads from its flake by closure
is the library's.

What it means for the project: section 4.8 of the plan can stand as written. The
builders take the three pins from whoever imports them and everything else from the
library, and a consumer needs no input for an upstream module a neusis module sits on.
Not shown: nix-darwin and home-manager in the consumer (same mechanism), and a consumer
that wants its own version of an upstream module, which would use `follows` on the
library's input.
