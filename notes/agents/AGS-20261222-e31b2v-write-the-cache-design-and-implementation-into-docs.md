---
id: AGS-20261222-e31b2v
type: agent_session
schema_version: 1
title: write the cache design and implementation into docs/
model: claude-opus-5-5
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-22T12:49+00:00
active: 2026-12-22T12:49+00:00
finished: 2026-12-22T13:05+00:00
created_entities: []
edited_entities: []
outcome: done             # done | failed | aborted | pending
created: 2026-12-22
author: agent:claude
---

## Task
Write the cache work (lab PR carpenter-shen-lab/neusis#15, the neusis attic module) into
`docs/`: implementation, motivation and the important decisions.

## What happened
- `docs/cache.md`: the two caches (harmonia on the lab machines, attic on spirit) and the
  neusis client module, why each is built that way, trust, what a down cache costs, the
  decisions with the experiments they rest on, operating, a current-status table (as of
  2026-12-22: nothing deployed, PR #15 a draft without its secrets) and the next steps.
- ADR-0036 (proposed): the lab machines share through harmonia, attic on spirit takes
  pushes from outside, every cache secret is made by a script; supersedes part of ADR-0014.
- Links from the ADR README, ADR-0014, `architecture.md`; `attic-cache-setup.md` marked
  superseded.
