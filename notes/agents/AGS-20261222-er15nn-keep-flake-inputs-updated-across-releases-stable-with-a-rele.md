---
id: AGS-20261222-er15nn
type: agent_session
schema_version: 1
title: "keep flake inputs updated across releases: stable with a release bump, or unstable everywhere"
model: ""
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-22T13:25+00:00
active: 2026-12-22T13:43+00:00
finished: 2026-12-22T17:14+00:00
created_entities: [EXP-20261222-er1bxe, RUN-20261222-er8zkx, RUN-20261222-fmkq2z]
edited_entities: []
outcome: done             # done | failed | aborted | pending
created: 2026-12-22
author: agent:claude
---

## Task
How to keep every flake input updated across releases, and whether to move to unstable.

## What happened
- [[EXP-20261222-er1bxe]]: 26.11 and unstable tried on the fleet in scratch clones.
- Recommended a bot step that moves the release branches; ank agreed: ADR-0037.
- Moved the fleet to 26.11 by hand and added `move-pins.yml`; the N1X kernel fixes went to
  anvesana (d626180).
