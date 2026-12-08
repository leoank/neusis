---
id: AGS-20261207-h8frmq
type: agent_session
schema_version: 1
title: move curiosity to the canary deploy group, out of CI
model: claude-opus-5-5
harness: claude-code
session_id: 9b085d1b-74e7-4533-a8e9-ec8f82dc15c8
host: curiosity
started: 2026-12-07T15:42+00:00
finished: 2026-12-07T15:50+00:00
created_entities: []
edited_entities: []
outcome: done             # done | failed | aborted | pending
created: 2026-12-07
author: agent:claude-neusis-curiosity-linux
---

## Task
Move curiosity off its own `deploy/live` group onto the branch rogue follows (Ank chose canary,
out of CI, over stable).

## What happened
- A deploy group gets `notInCi`: members CI leaves out (no checks, no matrix entry), checked to
  be members. curiosity joins canary with `notInCi = [ curiosity ]`; the `live` group goes.
  ADR-0029 (proposed) supersedes ADR-0020's `live` group. Tests: lib (matrix, notInCi, check),
  the registry pins, and curiosity's comin following `deploy/canary`.
- Found why no deploy branch had moved since 2026-12-04: darwin-rogue failed to evaluate in the
  gates because of my stylix hook fix (238b411), an `onChange` that defined the shell-theme
  file without a source on rogue. Ank had already fixed it on main (b305a9c); I added the test
  that fails on the old code. I had run only the Linux T0 then; the darwin set runs from Linux
  too.
- T0 393/393 for aarch64-linux and aarch64-darwin; T1 clean.
- curiosity's comin runs the `deploy/live` config until it runs this commit, which no promotion
  will bring it: one manual switch is needed.
