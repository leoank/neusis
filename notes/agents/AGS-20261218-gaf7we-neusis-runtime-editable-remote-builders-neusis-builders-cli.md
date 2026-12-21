---
id: AGS-20261218-gaf7we
type: agent_session
schema_version: 1
title: "neusis: runtime-editable remote builders (neusis builders CLI) and an attic client module with opt-in watch-store"
model: ""
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-18T14:51+00:00
finished: null
created_entities: [EXP-20261218-g6qqgr, RUN-20261218-g6qrsa, EXP-20261218-g76ptd, RUN-20261218-g8gf2f, RUN-20261218-ghyhd0, EXP-20261218-gj3pqx, RUN-20261218-gj5tyn, RUN-20261218-h2wtg9]
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-18
author: agent:claude
---

## Task
Ank (2026-12-18): keep a watch-store module in neusis to enable on some machines, not in the
lab PR; make lab admins' attic tokens able to create caches and push to any; say how rogue
uses attic; make the builders of ghost001, rogue and the others editable at runtime (the
tailnets are being switched), the runtime file being the whole list, edited with a `neusis
builders` subcommand.

## What happened
- Lab PR #15: `secrets/cache-users.nix`, admin tokens `--pull '*' --push '*' --create-cache
  '*'` (20f03a7); [[EXP-20261218-g6qqgr]] / [[RUN-20261218-g6qrsa]] in VMs.
- [[EXP-20261218-g76ptd]] / [[RUN-20261218-g8gf2f]] on rogue: Nix re-reads `builders = @file`
  each build; the host-key column works. Then build-client's `runtimeFile` (seeded once from
  the registry into `/etc/nix/builders`, kept as `builders.default`, `NIX_SSHOPTS` on the
  daemon), set by the distributed-builds feature; `neusis builders list|add|rm|reset` in the
  Go CLI; T0, Go tests and `vm-build-cluster` (a new `runtime` node) pass. ADR-0034.
- [[EXP-20261218-gj3pqx]]: attic watch-store pushes nothing on macOS ([[RUN-20261218-gj5tyn]]),
  a post-build-hook does; `agnosticModules/attic.nix` pushes with watch-store on NixOS and a
  background post-build-hook on darwin ([[RUN-20261218-h2wtg9]] with the module's hook). Off
  everywhere. ADR-0035, partly superseding ADR-0014.
- [[RUN-20261218-ghyhd0]] aborted: made under the wrong experiment when `yajna new` hung.
- Killed the rc2s2 Android emulator (9 days old) at ank's request, 2026-12-18.
- Not committed.

