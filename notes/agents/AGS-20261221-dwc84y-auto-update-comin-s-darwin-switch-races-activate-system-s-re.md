---
id: AGS-20261221-dwc84y
type: agent_session
schema_version: 1
title: "auto-update: comin's darwin switch races activate-system's reload, which relinks /etc to the old boot profile"
model: ""
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-21T12:38+00:00
finished: null
created_entities: [EXP-20261221-dwc865, RUN-20261221-dwk0ht]
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-21
author: agent:claude
---

## Task
comin's deploy of 2db981e failed on rogue (2026-12-21): the builders seed could not find
/etc/nix/builders.default. Ank: commit the seed fix (498094c, pushed) and work on the race.

## What happened
- Cause: the switch changed the /etc file list, so launchd reloaded activate-system, whose
  boot activation read the boot profile, which auto-update moved only in postActivation, and
  relinked /etc (and /run/current-system) to the old system mid-switch.
- [[EXP-20261221-dwc865]] / [[RUN-20261221-dwk0ht]]: moving the profile into preActivation
  with an EXIT trap that points it back on failure; mock activations pass. The first version
  (a quoted trap) failed nix-darwin's shellcheck in ank's darwin-rebuild; now a function.
  T0 466/466; rogue builds with the step after the switch check and before /etc and launchd.
- Not committed (the auto-update change).
