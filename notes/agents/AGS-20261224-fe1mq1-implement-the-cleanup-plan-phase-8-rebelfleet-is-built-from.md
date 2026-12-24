---
id: AGS-20261224-fe1mq1
type: agent_session
schema_version: 1
title: "Implement the cleanup plan, phase 8: rebelfleet is built from the library, with the same fleet"
model: ""
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-24T14:03+00:00
active: 2026-12-24T22:08+00:00
finished: 2026-12-24T22:30+00:00
created_entities: [REV-20261224-fe1ks4, EXP-20261224-fmgs09, RUN-20261224-fmgxdz, RUN-20261224-j8xt3e, EXP-20261224-g96vxj, RUN-20261224-g972gy, RUN-20261224-m5qekj]
edited_entities: [PHS-20261223-0gv1br]
outcome: done             # done | failed | aborted | pending
created: 2026-12-24
author: agent:claude-neusis-cleanup-rebelfleet
---

## Task
Phase 8 of `docs/cleanup-plan.md` (PHS-20261223-0gv1br), started at Ank's word: build
`leoank/rebelfleet` from the library so that it gives the same fleet, with no machine following it.

## What happened
- rebelfleet was built locally from the CLI's scaffold and compared with neusis's fleet after each step;
  Ank made the repository private and is who asked for each push and merge.
- Two experiments: one deploy key for what reads the repository, and runners that belong to an account.
  Both changed the design: comin's user has to be set, and a job has to keep its machine's nix settings.
- The library got what the fleet needed: the deploy key, `neusis.runner`, test helpers for a fleet, a
  version on a jailed agent.
- CI runs on spirit, the sparks, curiosity and rogue, and is on; the bot has landed its first update.
- What only the cutover can show is listed at the end of the phase's Notes.
