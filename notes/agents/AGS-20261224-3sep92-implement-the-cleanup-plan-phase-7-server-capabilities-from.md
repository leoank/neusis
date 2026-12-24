---
id: AGS-20261224-3sep92
type: agent_session
schema_version: 1
title: "Implement the cleanup plan, phase 7: server capabilities from the lab repo, the lab-server example, the parity table"
model: ""
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-24T03:27+00:00
active: 2026-12-24T13:18+00:00
finished: 2026-12-24T13:19+00:00
created_entities: [REV-20261224-3seyax, EXP-20261224-435dk3, RUN-20261224-4361rb]
edited_entities: [PHS-20261223-0gv1ka]
outcome: done             # done | failed | aborted | pending
created: 2026-12-24
author: agent:claude-neusis-cleanup-server
---

## Task
Phase 7 of `docs/cleanup-plan.md` (PHS-20261223-0gv1ka), started at Ank's word while main's pipeline
ran: port the server capabilities, `examples/lab-server`, the parity table, and with Ank's
go-ahead remove `old_modules/`. By the rules of the other phases: commits here, no merge or push.

## What happened
- Ank decided the marked items of appendix C first, asked with what the lab runs today; the answers
  are in the phase's Notes.
- Thirteen new capabilities and four new parts of `metrics` and `disk-alert`, each with its tests;
  three VM tests; `examples/lab-server`; the parity table as an experiment.
- Found on the way: a member of the lab's shared group can become root through the directory setup
  (in the phase's Notes). Told Ank, since the lab's servers have it.
- Decided without asking: images by nixpkgs' builders and without secrets; NFS 4 alone; ssh forwards
  X11 as the lab's does; large homes are named by `disk-alert`, not by a script of their own.
- At Ank's word `old_modules/` and `.gitmodules` went, and the login at boot got off the boot's path;
  as `Type=exec`, not the 30 seconds first proposed, since curiosity's journal has slow logins that
  succeeded.
