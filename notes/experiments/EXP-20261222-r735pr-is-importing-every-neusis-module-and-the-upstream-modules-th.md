---
id: EXP-20261222-r735pr
type: experiment
schema_version: 1
title: Is importing every neusis module, and the upstream modules they need, into a bare machine or home free of effect, so the builders can import them all and machine files only enable things?
asks: Is importing every neusis module, and the upstream modules they need, into a bare machine or home free of effect, so the builders can import them all and machine files only enable things?                # what it asks; with found:, its line in lists
found: "Nearly: on NixOS every neusis system module and home-manager, agenix and comin are inert when imported; agenix-rekey needs a master identity, `tailscale` acts on darwin without enable (a bug), home `secrets` is on by default, and umbrellas clash with their separately exported tools"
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
ADR-0005 says a reusable module does nothing until enabled. If that holds for every
module, and for the upstream modules they sit on (home-manager, agenix, agenix-rekey,
comin), the system builders could import all of them into every machine, as NixOS does
with its own modules, and a machine file would hold only `enable` lines and data: no
import list, and no way to forget the platform import ADR-0004 asks for. The cleanup plan
([[AGS-20261222-qh4k6s]]) wants this. Does importing them all leave a bare machine's and
a bare home's derivation unchanged, and if not, which modules act on import?

## Hypothesis and predictions
H1: every `flake.agnosticModules.*` module and the four upstream system modules are
without effect when imported and not enabled. If true we expect the fixture NixOS
machine's `system.build.toplevel.drvPath` and the fixture darwin machine's
`system.drvPath` to be the same with and without them. If false we expect a different
`drvPath` or an evaluation error (an option without a default, a failing assertion),
and adding the modules one at a time names the ones that act; those stay out of the
default set or get an enable gate.

H2: the same for `flake.homeModules.*` on the fixture home's `activationPackage`. Known
before the run: `homeModules.secrets` defaults to enabled and asserts, and
`terminal-velocity` has no umbrella enable, so H2 is expected to fail for at least
`secrets`; the run says which others.

## Plan
1. One script, eval only, through `self.neusis.lib.tests.{evalNixos,evalDarwin,evalHm}`:
   the bare fixture's root derivation, then with all neusis modules of that class and the
   upstream modules imported, then, when the two differ or the second fails, one module at
   a time against the bare fixture.
2. Record per class: equal or not, and the modules that change the derivation or fail.

## Success criteria
For each of NixOS, darwin and home-manager: a verdict (all inert, or the list of modules
that are not, each with what happened), from one script at a recorded commit.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-22, resting on [[RUN-20261222-r7351n]].

H1 holds on NixOS and all but holds on darwin. With home-manager, agenix, agenix-rekey
and comin imported and all twelve neusis system modules beside them, the fixture NixOS
machine's toplevel is the same derivation as the bare fixture's. Two exceptions:

- agenix-rekey fails an assertion as soon as it is imported without a master identity
  (`age.rekey.masterIdentities or age.rekey.extraEncryptionPubkeys must be set`); given
  one, it is inert. A builder may import it only for a lab that declares its secrets.
- `tailscale` changes the darwin system when imported and not enabled. That breaks
  ADR-0005, and no test pins it; the cause was not looked for here.

H2 fails where expected and in one place not expected. `homeModules.secrets` is on by
default and asserts (by design). And the 28 tools exported apart
(`supercharged-git-<tool>`, `supercharged-shell-<tool>`, `terminal-velocity-<tool>`)
cannot be imported beside the umbrella that already imports them: the same option is
declared twice. Without those and `secrets`, all home modules together leave the home's
activation package unchanged.

What it means for the project: the builders can import every neusis module of a
machine's class, and a machine file then holds enables and data only, once (1) the
darwin tailscale module is made inert and (2) the tools are no longer exported apart
from their umbrellas. The secrets modules cannot join that set as this draft first
said. The pre-review of [[REV-20261222-rg6ej3]] (T1, T2) showed, with probes of its
own, that the system `secrets` module fails without agenix-rekey's options even when
not enabled ("The option `age.rekey' does not exist"), and that the home `secrets`
module imports agenix-rekey itself, so giving it an `enable` does not make it inert.
agenix, agenix-rekey and the neusis `secrets` module therefore travel together, outside
the default set: imported by name until a lab can say it has secrets, and added by the
builders, with the lab's master identity, from then on (section 4.3 of
`docs/cleanup-plan.md`). The same pre-review confirmed what this run showed one module
at a time: all darwin modules but tailscale, imported together, leave the bare
fixture's derivation as it was.

The comparison this run makes, bare fixture against fixture with everything imported,
belongs in the test suite as the check that "nothing happens until enabled" stays true.
