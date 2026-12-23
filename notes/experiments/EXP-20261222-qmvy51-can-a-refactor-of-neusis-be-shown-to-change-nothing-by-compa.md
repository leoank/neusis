---
id: EXP-20261222-qmvy51
type: experiment
schema_version: 1
title: Can a refactor of neusis be shown to change nothing by comparing every host's and home's derivations before and after, although the flake's source path leaks into them?
asks: Can a refactor of neusis be shown to change nothing by comparing every host's and home's derivations before and after, although the flake's source path leaks into them?                # what it asks; with found:, its line in lists
found: "Yes, and more simply than predicted: the source path does not reach any host or home, so equal `drvPath`s are the proof; a docs change and a file move leave all 13 roots identical, a real change is caught, about a minute per comparison"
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
The cleanup plan ([[AGS-20261222-qh4k6s]]) moves and renames most of `modules/` and
promises that no machine or home changes. The nix-unit suite pins chosen values per
module, not a whole configuration, and much of it will be rewritten by the same refactor,
so it cannot be the only witness. A derivation is the whole configuration: if every
host's system derivation and every home's activation package is the same before and
after a step, the step changed nothing. But a host's derivation is expected to depend on
the flake's own source path (rekeyed secrets are read as paths under it, `self` goes
into specialArgs), so its `drvPath` should differ after any commit, even one that only
touches docs. Can the derivations be compared with that dependency factored out, fast
enough to run after every step of a refactor?

## Hypothesis and predictions
H1: the source path is the only thing a no-op change moves. If true we expect: a
docs-only change gives a different `drvPath` for every system (and perhaps every home),
and after rewriting each changed derivation with the source path, its own output paths
and its changed inputs replaced by tokens (bottom-up, so an input stands for its
rewritten content), every root compares equal. A file moved without changing what it
declares compares equal too. A real change (a package added to one machine) compares
different for that machine only, and the report names the derivation where the
difference starts. If false we expect roots that still differ after the rewrite on a
docs-only change; the report then says what else leaks (a revision, a timestamp, an
evaluation-order effect) and the plan needs another witness.

H2: the comparison of all three systems and all ten homes takes minutes, not tens of
minutes, on rogue with a warm eval cache for the base tree, so it can run after each step.

A by-product either way: the list of derivations that carry the source path, which are
rebuilt on every commit on every host.

## Plan
1. `oracle.py` in the run's directory: export two trees (a commit with `git archive`, or
   the tracked files of the working tree), evaluate each as a `path:` flake (no `rev`),
   instantiate `nixosConfigurations.*.config.system.build.toplevel`,
   `darwinConfigurations.*.system` and `homeConfigurations.*.activationPackage`, read the
   closures with `nix derivation show -r`, and compare each root after the rewrite above.
   Derivations with the same path in both trees are equal by definition and are not read.
2. `run.sh` makes four trees from HEAD in a temporary directory: `base` (HEAD), `docs`
   (a line appended to `docs/overview.md`), `move` (`features/agnostic/remote-access.nix`
   moved to `features/remote-access.nix`), `real` (`pkgs.hello` added to ghost001's
   `environment.systemPackages`), and compares each of the last three with `base`.
3. Record per comparison: roots whose `drvPath` differs, roots that differ after the
   rewrite, how many derivations carry the source path, and wall time.

## Success criteria
`docs` and `move`: every root's `drvPath` differs or not as it may, but zero roots differ
after the rewrite. `real`: exactly the root that contains ghost001's system
(`nixos-ghost001`) differs, and the report names a
derivation whose difference is the added package. Wall time per comparison is recorded.
The run is not a success if the tool needs a build (import from derivation) to compare.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-22, resting on [[RUN-20261222-qn161j]].

H1's premise was wrong and the answer is better for it. A change that touches only docs,
and a module file moved to another directory, each left the `drvPath` of all 13 roots
(rogue's system, ghost001's and curiosity's, and ten homes) exactly as it was: 68,155
derivations in the closures, none differing, and the flake's source path an input of
none of them. Paths under the flake (rekeyed secrets, key files) reach a derivation as
copies of the single file, addressed by content, not as the source tree. So the
comparison needs no rewriting when both trees are evaluated the same way: equal
`drvPath` means the same system. A package added to ghost001 changed `nixos-ghost001`
and nothing else, and the report named the new derivation.

H2 holds: 43 s to evaluate a tree's 13 roots (93 s for two cold trees) and 20 s to read
and compare the closures, so a comparison after every step of a refactor costs about a
minute.

What it means for the project: the cleanup can state "no machine or home changed" as a
checked fact per commit, with `oracle.py` as the check, and the same check compares the
fleet built from another repository against the fleet built here. Two limits. The trees
must be evaluated as `path:` flakes (or `system.configurationRevision` differs by
commit). And equality says nothing about a host that no root covers: a capability no
machine uses is witnessed only by its nix-unit tests. The rewrite stays in the tool for
the cross-repository comparison, where the library becomes an input of the fleet and
may reach `nix.registry`.
