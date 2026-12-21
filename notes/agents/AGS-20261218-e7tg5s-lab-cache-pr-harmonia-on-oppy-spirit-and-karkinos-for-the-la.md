---
id: AGS-20261218-e7tg5s
type: agent_session
schema_version: 1
title: "lab cache PR: harmonia on oppy, spirit and karkinos for the lab, attic on spirit for ank's machines and CI"
model: ""
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-18T12:57+00:00
finished: null
created_entities: [EXP-20261218-e7thr5, RUN-20261218-e7ycvf, EXP-20261218-ft2vw8, RUN-20261218-ft5h64]
edited_entities: []
outcome: done             # done | failed | aborted | pending
created: 2026-12-18
finished: 2026-12-18T13:10+00:00
author: agent:claude
---

## Task
Ank asked whether spirit needs to push to attic and how attic compares with harmonia, then
chose both in the lab PR: harmonia on oppy, spirit and karkinos for the lab, attic on spirit
for ank's own machines and CI.

## What happened
- [[EXP-20261218-e7thr5]] / [[RUN-20261218-e7ycvf]]: all hypotheses held in three VMs (run 1
  found karkinos's hostname is `GPFDA-11A`; peers now use `neusis.tailscale.hostName`).
- Lab clone `ank/attic-cache` 99040a6: `machines/common/cache.nix` (harmonia + substituters +
  both keys), watch-store and the machine token dropped, generator renamed
  `scripts/cache-secrets.sh` and makes the harmonia key, port 5000 on tailscale0. Pushed to
  draft PR #15 with a new title and body.
- Waiting on ank: run `scripts/cache-secrets.sh` in the lab repo, then commit the `.age` files
  and both `.pub` files.
- [[EXP-20261218-ft2vw8]] / [[RUN-20261218-ft5h64]]: an unreachable peer costs ~34 s per nix
  command, not per path; every new command pays it again.
