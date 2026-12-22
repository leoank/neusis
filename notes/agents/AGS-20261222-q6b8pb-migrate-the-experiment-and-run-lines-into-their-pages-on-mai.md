---
id: AGS-20261222-q6b8pb
type: agent_session
schema_version: 1
title: migrate the experiment and run lines into their pages on main, and retire neusis/curiosity-eduroam
model: claude-opus-5-6
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-22T21:06+00:00
active: null              # last activity; `yajna log` moves it (ADR-0057)
finished: 2026-12-22T21:10+00:00
created_entities: []
edited_entities: []
outcome: done             # done | failed | aborted | pending
created: 2026-12-22
author: agent:claude
---

## Task
Run `yajna migrate-lines` on main, compare it with the same migration on
`neusis/curiosity-eduroam` (2026-12-21, never merged), then drop that branch.

## What happened
- yajna 0.65.0 moved 122 lines into 114 pages. On the 64 pages the branch had migrated, the
  `asks:` and `found:` lines are the same.
- 114 of the 122 lines were kept word for word; the other 8 were the placeholder "compute run,
  not yet described", replaced by the run's own text. RUN-20261211-rc86z7's was cut
  mid-sentence and is completed from its notes.
- EXP-20261214-ed8n6r and EXP-20261214-ed8pcx already had a `found:`, so their lines stayed in
  `notes/README.md`; moved into `asks:` by hand.
- The branch's other two commits (the yajna skill, yajna 0.64.6) were already on main or older
  than it.
