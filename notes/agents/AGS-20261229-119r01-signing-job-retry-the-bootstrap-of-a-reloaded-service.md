---
id: AGS-20261229-119r01
type: agent_session
schema_version: 1
title: "Signing job: retry the bootstrap of a reloaded service"
model: claude-opus-5-6
harness: claude-code
session_id: 4c00869e-fc4b-49ef-967f-c2a41b4f65ba
host: rogue
started: 2026-12-29T00:56+00:00
active: null              # last activity; `yajna log` moves it (ADR-0057)
finished: 2026-12-29T01:07+00:00
created_entities: []
edited_entities: []
outcome: done
created: 2026-12-29
author: agent:claude
---

## Task

The signing job reloads a service onto its new signed copy with one bootout and one
bootstrap. On a Mac whose comin moved to a signed copy the bootstrap failed (5: Input/output
error) and comin stayed down. Try the bootstrap again, and test it.

## What happened

`reload` in `modules/signing/lib.nix` now tries the bootstrap up to 45 times, a second apart.

Checked on rogue with a throwaway launchd agent that ignores SIGTERM and has 25 s to stop:
bootout returned at once and the old script left the agent down with the same error 5. The
first version of the fix, 15 tries, gave up too early; with 45 the agent was running again
after 25 s. This was a probe by hand, with no run recorded.

T0 567/567, T1 passes, rogue builds from rebelfleet with this checkout.
