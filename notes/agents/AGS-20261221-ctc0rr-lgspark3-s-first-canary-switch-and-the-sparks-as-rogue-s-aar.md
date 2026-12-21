---
id: AGS-20261221-ctc0rr
type: agent_session
schema_version: 1
title: lgspark3's first canary switch, and the sparks as rogue's aarch64-linux builders in real use (ADR-0032)
model: claude-opus-5-5
harness: claude-code
session_id: dd19f2b9-9049-468a-90f4-cca36fb4e07c
host: rogue
started: 2026-12-21T11:40+00:00
finished: 2026-12-21T11:45+00:00
created_entities: []
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-21
author: agent:claude
---

## Task

Items 1 and 2 of the open LMB work: confirm lgspark3's first switch from `deploy/canary`,
and check the sparks as rogue's aarch64-linux builders in real use (ADR-0032).

## What happened

- lgspark3's tick has switched on its own since 2026-12-16, from `deploy/canary` since
  2026-12-18; it is on 1daa86c, canary's head. dinit, saarthi-node, saarthi-shells and sandhi
  run. saarthi-node warns every 5 min that `~/.claude/.credentials.json` is missing (harmless).
- rogue's `/etc/nix/machines` lists lgspark1, 3, 4, 5 and ghost001 for aarch64-linux.
- Six uncacheable 45 s probe builds (`--max-jobs 0`) spread over all five and took 52 s.
  The first attempt finished instantly: a bare `/bin/sh` builder on the sparks has no PATH.
- Four `hello` builds with a nonce attribute (inputs shipped from rogue) built one per spark
  in 48 s, with no daemon disconnects.
- Ticked both items in `docs/lmb/spark-homes.md`.

