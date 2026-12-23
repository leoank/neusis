---
id: EXP-20261222-qkqyyn
type: experiment
schema_version: 1
title: Can one system module import its own platform-specific input module by reading the module class (_class) on nixpkgs, nix-darwin and home-manager 26.11, so machines stop importing the input module, the neusis module and the feature separately?
asks: Can one system module import its own platform-specific input module by reading the module class (_class) on nixpkgs, nix-darwin and home-manager 26.11, so machines stop importing the input module, the neusis module and the feature separately?                # what it asks; with found:, its line in lists
found: "Yes: `_class` is a module argument on NixOS, nix-darwin and home-manager 26.11 and `imports` may depend on it, so one module can import its own platform dependency"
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
Every machine file imports three things for one capability: the upstream input's
platform module (`inputs.comin.nixosModules.comin`), the neusis module
(`self.nixosModules.auto-update`) and the feature that configures it
(`self.neusis.features.agnostic.auto-update`). ADR-0004 put the first of these on the
machine because an agnostic module cannot choose `nixosModules` or `darwinModules` inside
`imports` from `pkgs` (infinite recursion) nor from `options` (not available to
`imports`). The module system has since grown a notion of class (`nixos`, `darwin`,
`homeManager`). Can a module read its class as an argument and pick its imports from it,
on the releases the fleet runs (nixpkgs, nix-darwin and home-manager 26.11, as locked
in `flake.lock`)? The cleanup plan ([[AGS-20261222-qh4k6s]]) wants one import per
capability; this decides how.

## Hypothesis and predictions
H1: the module system passes `_class` as a module argument that `imports` may depend on,
and NixOS, nix-darwin and home-manager each set it (`nixos`, `darwin`, `homeManager`).
If H1 is true we expect a module `{ _class, ... }: { imports = lib.optional (_class ==
"nixos") <a nixos-only module> ++ lib.optional (_class == "darwin") <a darwin-only
module>; }` to evaluate inside `nixosSystem`, `darwinSystem` and
`homeManagerConfiguration` with no infinite recursion, each seeing its own class; then
an agnostic module imports its own platform dependencies and the plan collapses the
three imports into one. If false we expect `_class` to be missing (a "function called
without required argument" error), null in some evaluator, or recursion when `imports`
reads it; then the plan generates one wrapper per class from an aspect file
(`{ shared; nixos; darwin; }` to `nixosModules.<x>` and `darwinModules.<x>`, each a
plain `imports` list), which needs nothing from the module system.

H2: a home-manager module evaluated *inside* a system (the `home-manager.users.<name>`
submodule) also sees `_class == "homeManager"`, so a module can tell a home from a system.

## Plan
1. One script evaluates, against the flake's locked inputs and with no build, a probe
   module under four evaluators: `nixpkgs.lib.nixosSystem`, `darwin.lib.darwinSystem`,
   standalone `home-manager.lib.homeManagerConfiguration`, and home-manager as a NixOS
   submodule. The probe reads `_class` in its argument list, sets an option to it, and
   picks an import from it (a module that only exists for that class: it sets
   `systemd.services.probe` on NixOS and `launchd.daemons.probe` on darwin).
2. Record for each evaluator: the class seen, whether the class-chosen import took
   effect, or the error.
3. Repeat the system probes through `self.neusis.lib.neusisOS.mkNeusisOSModules`' own
   path, by importing the probe into the tests' fixture machine, to see that nothing in
   the builders strips the argument.

## Success criteria
A table of evaluator, `_class` seen and class-chosen import (applied or error) for the
four evaluators, from one script run at a recorded commit. H1 holds only if all of
NixOS, nix-darwin and standalone home-manager give their class and apply the import.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-22, resting on [[RUN-20261222-qkxwx3]].

H1 and H2 hold. Under `nixosSystem`, `darwinSystem`, standalone
`homeManagerConfiguration` and home-manager inside NixOS, a module that takes `_class`
in its arguments sees `nixos`, `darwin`, `homeManager` and `homeManager`, and an import
chosen from it applies with no recursion; the same through the neusis test evaluators,
so nothing in the builders' specialArgs gets in the way. A flake-parts module sees
`flake`.

What it means for the project: the rule in ADR-0004 that the machine imports the
platform-specific input module is no longer forced. A module can import
`inputs.comin.nixosModules.comin` or `inputs.comin.darwinModules.comin` itself, and can
choose its platform keys from `_class` instead of `options ? systemd`. One import per
capability becomes possible; the plan supersedes that part of ADR-0004. Not checked
here: whether every upstream module the fleet imports (comin, agenix, agenix-rekey,
sandhi, anvesana, saarthi, nitya) tolerates being imported from inside another module
rather than from the machine's list; the module system makes no difference between the
two, so none is expected.
