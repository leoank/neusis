---
id: EXP-20261221-dwc865
type: experiment
schema_version: 1
title: On darwin, if auto-update points the boot profile at the new system at the start of activation (after neusis-switch-check) and an EXIT trap points it back when the activation fails, does a failed activation leave the boot profile where it was, a successful one move it, and a manual darwin-rebuild keep its own behaviour?
found: moving the boot profile first, with an EXIT trap pointing it back on failure, keeps only successful activations and ends the race; a killed one keeps the new system
asks: On darwin, if auto-update points the boot profile at the new system at the start of activation (after neusis-switch-check) and an EXIT trap points it back when the activation fails, does a failed activation leave the boot profile where it was, a successful one move it, and a manual darwin-rebuild keep its own behaviour?                # what it asks; with found:, its line in lists
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-21
author: agent:claude
protocols: []
materials: []
tags: [auto-update, comin, darwin, activation]
review: pending
---

## Question
comin's switch of 2db981e on rogue failed on 2026-12-21: it added an /etc file
(`nix/builders.default`), which changes nix-darwin's `activate-system-start` (it embeds the
/etc file list), so the activation's launchd step reloaded `org.nixos.activate-system`, whose
RunAtLoad boot activation reads `/nix/var/nix/profiles/system`. auto-update points that
profile at the new system only in postActivation (fix(auto-update) dabe1fb: only an
activation that got through everything moves it), so the boot activation relinked /etc and
/run/current-system to the old system mid-switch, and nothing relinks /etc after. A manual
`darwin-rebuild` sets the profile before activating, so it never races.

Candidate fix (A): point the profile at the new system in preActivation, after
neusis-switch-check, and set an EXIT trap that points it back when the activation exits
non-zero. Does that keep the property dabe1fb wanted?

## Hypothesis and predictions
- H1: comin-like (profile on the old system), the activation succeeds: the profile is on the
  new system, and a step during the activation (where the boot activation would run) already
  reads the new system.
- H2: comin-like, a later step fails under nix-darwin's `set -e` / `pipefail` (a plain
  command, a pipeline, the last postActivation step): the profile is back on the old system
  and the script's exit status is the failing command's.
- H3: darwin-rebuild-like (profile already on the new system): success or failure leave it
  there, as today.
- H4: the activation killed with SIGTERM mid-way: the profile is back on the old system. If
  false, a killed activation leaves the new system as the boot one (what darwin-rebuild does
  anyway).

## Plan
1. RUN on rogue, nothing changed: a mock activation with nix-darwin's header (`#!/usr/bin/env
   -i bash`, `set -e`, `set -o pipefail`), the candidate preActivation snippet, middle steps
   and the candidate's postActivation (none), against a profile in a temporary directory with
   two store paths as the old and new systems; each case run in a fresh profile.

## Success criteria
H1 to H3 hold; H4 recorded either way (it decides whether to also trap signals).

## Runs

- [[RUN-20261221-dwk0ht]] mock activation on rogue: a failure under `set -e` (command, pipeline, exit 3, last step) points the profile back with the exit status kept; success moves it and the middle of the activation already sees it; darwin-rebuild's case is untouched; SIGTERM leaves the new system
- [[RUN-20261221-gcg58n]] live comin deploys on rogue that add and then remove an /etc file, so nix-darwin reloads activate-system mid-switch: both deploys left /etc, /run/current-system and the boot profile on the deployed system

## Conclusion
Draft, for ank to approve. Positive for H1 to H3: pointing the boot profile at the new system
first, with an EXIT trap (a function, for nix-darwin's shellcheck) that points it back when
the activation fails, keeps what dabe1fb wanted (only a successful activation keeps it) and
removes the race, since activate-system's boot activation now reads the new system. H4: a
killed activation keeps the new system, as darwin-rebuild; comin's activation is not killed
when comin restarts (the module abandons its process group), so no signal trap is added.
Checked in the real activate script of rogue (build only): the step comes after the switch
check and before /etc and the launchd step. On real comin deploys ([[RUN-20261221-gcg58n]]),
one adding and one removing an /etc file, activate-system was reloaded mid-switch and rogue
ended on the deployed system both times.
