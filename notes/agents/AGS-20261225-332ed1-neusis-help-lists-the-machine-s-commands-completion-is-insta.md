---
id: AGS-20261225-332ed1
type: agent_session
schema_version: 1
title: neusis --help lists the machine's commands, completion is installed, and kanata's second macOS permission
model: ""
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-25T02:49+00:00
active: 2026-12-25T02:55+00:00
finished: null
created_entities: []
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-25
author: agent:claude-neusis-cli-help
---

## Task
Ank: kanata has not worked on rogue for two days; `neusis --help` should list every command; neusis's
completion does not work on rogue.

## What happened
- kanata 1.12 came with the nixpkgs of 2026-12-22 and ends at every start without macOS's Accessibility
  (1.11 needed Input Monitoring alone): 3044 starts by 2026-12-25 02:47 UTC. Only Ank can grant it. The
  signed copy is valid and its requirement unchanged, so once should do. Written into the module and
  `docs/darwin-signing.md`.
- `neusis --help` was cobra's, which knew the built-ins; the extensions are commands of it now.
- No package installed a completion, on any machine. The core's does now, for the extensions as well.
