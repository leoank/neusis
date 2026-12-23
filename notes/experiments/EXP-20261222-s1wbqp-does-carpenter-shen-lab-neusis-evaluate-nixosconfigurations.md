---
id: EXP-20261222-s1wbqp
type: experiment
schema_version: 1
title: Does carpenter-shen-lab/neusis evaluate nixosConfigurations.oppy from rogue at its own lock, without building?
asks: Does carpenter-shen-lab/neusis evaluate nixosConfigurations.oppy from rogue at its own lock, without building?                # what it asks; with found:, its line in lists
found: "Yes: oppy evaluates to a toplevel derivation in about four minutes with no build, and the lab's values already differ from old_modules on the firewall, the nvidia driver and the IOMMU"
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
The plan's server phase (phase 5) checks its ported modules against the lab's running
configuration of oppy by comparing evaluated option values. That needs
`carpenter-shen-lab/neusis` to evaluate `nixosConfigurations.oppy` from rogue, at the
lab repo's own lock, without building anything.

## Hypothesis and predictions
H1: it evaluates. If true we expect a toplevel `drvPath` and a few option values
(kernel modules, the ZFS pools' datasets, groups) read from the evaluated configuration.
If false we expect a fetch error (a private input), an error that needs a secret or a
local path, or import from derivation asking for a build; the parity table is then made
by reading the lab's files.

## Plan
1. Clone the lab repo into a temporary directory with `gh` (so no token is handed to
   nix), then `nix eval` the toplevel `drvPath` of oppy from the clone, with a time
   limit, and on success a handful of option values.

## Success criteria
Either the `drvPath` and the values, or the first error and what it asks for.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-22, resting on [[RUN-20261222-s1wc7a]].

H1 holds. From a clone of `carpenter-shen-lab/neusis` at ea49d15, rogue evaluated
`nixosConfigurations.oppy` to its toplevel derivation in 255 s without building
anything, and read option values from the configuration. The repo has four hosts:
chiral, karkinos, oppy and spirit; spirit is there, though it was never in
`old_modules/`.

The values read already differ from what `old_modules/` has, on three of the points the
port list marked for a decision: the firewall is on (v1 turned it off), the nvidia
driver is 580.159.03 (v1 pinned 565.57.01), and the kernel runs with `amd_iommu=on
iommu=pt` (v1 had `amd_iommu=off`). One ZFS pool, `work`, as in v1.

What it means for the project: the parity table of the plan's server phase can be made
from evaluated values, by a script, and "lab repo first" (D11) is confirmed as more than
a preference: porting from `old_modules/` would have reintroduced three settings the lab
has since changed.
