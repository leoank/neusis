---
id: EXP-20261222-s1w9ks
type: experiment
schema_version: 1
title: Are the other upstream modules the fleet imports (sandhi, saarthi, nitya, anvesana, disko, bootvine, nix-homebrew, mac-app-util, stylix, yajna) without effect when imported and not enabled?
asks: Are the other upstream modules the fleet imports (sandhi, saarthi, nitya, anvesana, disko, bootvine, nix-homebrew, mac-app-util, stylix, yajna) without effect when imported and not enabled?                # what it asks; with found:, its line in lists
found: "Yes for all but one: every upstream system module the fleet imports is inert alone, and every home module except mac-app-util's"
project: PRJ-0001
status: concluded
outcome: positive
influenced_by: [EXP-20261222-r735pr]
created: 2026-12-22
author: agent:claude
protocols: []
materials: []
tags: []
review: approved
approval: {by: ank, on: 2026-12-23, in: REV-20261222-rg6ej3}
---

## Question
[[EXP-20261222-r735pr]] showed that neusis's own modules and home-manager, agenix,
agenix-rekey and comin can be imported into every machine with no effect. The cleanup
plan (`docs/cleanup-plan.md`, D7) has the builders import every module, and leaves open
whether the other upstream modules the fleet imports can join that set: sandhi, saarthi,
nitya, anvesana's monitor, disko, bootvine, nix-homebrew, and on the home side sandhi,
saarthi, nitya, yajna, stylix and mac-app-util.

## Hypothesis and predictions
H1: a module that declares options behind an `enable` is inert on import. If true we
expect the fixture's root derivation to be unchanged with each of them imported alone.
If false for a module we expect a different derivation or an evaluation error, and that
module stays an explicit import in the machine or bundle that uses it. Expected to act
on import, from what they are for: mac-app-util (it changes how apps are linked),
stylix (it themes on import unless disabled), nix-homebrew. anvesana's `n1x` and
`n1x-desktop` are hardware profiles and are not candidates; they are left out.

## Plan
1. The script of [[RUN-20261222-r7351n]] with the upstream list replaced: each module
   alone against the bare fixture (NixOS, darwin, home), root derivations compared.

## Success criteria
A verdict per module: inert, derivation differs, or the error.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-22, resting on [[RUN-20261222-s1w92h]].

H1 holds for 24 of the 25 imports tried. On NixOS: sandhi, sandhi-relay, saarthi-hub,
nitya's server and token-probe, anvesana-monitor, disko and bootvine. On darwin: sandhi,
anvesana-monitor and nix-homebrew. In a home, on darwin and on Linux: sandhi,
saarthi-node, nitya's node, yajna's node and hub, stylix, and agenix. Each leaves the
bare fixture's root derivation as it was. mac-app-util's home module changes the home
when imported, as predicted. Two predictions were wrong: stylix and nix-homebrew are
inert on import.

What it means for the project: with [[EXP-20261222-r735pr]], the builders can import
every upstream module the fleet uses except mac-app-util, which stays an import by
name, and agenix-rekey, which needs the lab's master identity. Not shown: that they stay
inert when all are imported together; the inert test in the suite will be that check.
