---
id: AGS-20261225-2zbjcr
type: agent_session
schema_version: 1
title: "Cleanup phase 9: the cutover to rebelfleet"
model: ""
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-25T02:42+00:00
active: null              # last activity; `yajna log` moves it (ADR-0057)
finished: null
created_entities: [REV-20261225-2zbj56]
edited_entities: [PHS-20261223-0gv2y7]
outcome: pending          # done | failed | aborted | pending
created: 2026-12-25
author: agent:claude-neusis-cleanup-rebelfleet
---

## Task
Phase 9 of `docs/cleanup-plan.md`, [[PHS-20261223-0gv2y7]]: Ank switches each machine and home to
rebelfleet by its `docs/cutover.md`; I check each and correct the guide.

## What happened
The day's log has the times. rogue, curiosity, the homes on karkinos, oppy and spirit and those on the
four sparks follow rebelfleet since 2026-12-25, at a1592ae. ghost001 waits for `deploy/anklab/stable`.
The guide was wrong once: cslab's servers take no unsigned path from rogue, so their homes build there.
