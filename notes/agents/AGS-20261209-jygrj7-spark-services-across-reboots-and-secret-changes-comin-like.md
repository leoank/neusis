---
id: AGS-20261209-jygrj7
type: agent_session
schema_version: 1
title: spark services across reboots and secret changes; comin-like updates on the sparks
model: claude-opus-5-5
harness: claude-code
session_id: dd19f2b9-9049-468a-90f4-cca36fb4e07c
host: rogue
started: 2026-12-09T17:15+00:00
finished: 2026-12-10T18:40+00:00
created_entities: [EXP-20261209-jygrnc, RUN-20261209-jyxab7, RUN-20261209-kgmwa7]
edited_entities: [PHS-20261202-jt9nf7]
outcome: done             # done | failed | aborted | pending
created: 2026-12-09
author: agent:claude
---

## Task
Ank, 2026-12-09: drop the Claude login, the dangling `~/.nix-profile` and `saarthi ctl` from
the sparks' pending list; make the spark services survive a reboot and restart when their
secrets change, with something like comin running on the sparks.

## What happened
- Found that the secrets lived in `/run/user/<uid>`, which logind removes with kumar's last
  session, and that `RemoveIPC` rules out `/dev/shm`.
- [[EXP-20261209-jygrnc]] (positive, draft): cron runs the launcher without a session
  ([[RUN-20261209-jyxab7]]); a cron switch needed `USER`.
- Ank chose `deploy/canary`, signatures checked like comin, a tick every minute.
- Built `launcher tick` (1d002be): the cron line, secrets on `/ssd`, a restart when the secrets
  change, the signed follow. Checked on lgspark4 ([[RUN-20261209-kgmwa7]]); lgspark1 and 5
  bootstrapped by hand.
- lgspark1 and 5 followed canary to ce38d9d by themselves, then stuck: a dinit started by a
  tick inherited the tick's lock. Fixed in f703a4f; all three sparks switched to it and dinit
  restarted from ssh.
- ADR-0030 drafted for the tick; architecture.md and spark-homes.md point to it.
- Left: an actual reboot, and canary's next move to confirm the fix.
