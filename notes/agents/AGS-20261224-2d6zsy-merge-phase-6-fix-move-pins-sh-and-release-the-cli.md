---
id: AGS-20261224-2d6zsy
type: agent_session
schema_version: 1
title: Merge phase 6, fix move-pins.sh and release the CLI
model: ""
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-24T02:11+00:00
active: 2026-12-24T02:11+00:00              # last activity; `yajna log` moves it (ADR-0057)
finished: 2026-12-24T02:20+00:00
created_entities: []
edited_entities: [PHS-20261223-0gv01t]
outcome: done             # done | failed | aborted | pending
created: 2026-12-24
author: agent:claude-neusis-cleanup-cli
---

## Task
Ank approved phase 6 (REV-20261223-emmvjs) and asked for the rest: fix `move-pins.sh`, merge into
`main`, push it and `gh-pages`, and tag the CLI's first release. Not to try rogue's build again.

## What happened
- `move-pins.sh` looked for a release branch with `| grep -q` under pipefail, as `neusis ts switch`
  did. Against GitHub's lists of today it does not fail; with a stubbed `git ls-remote` that is slow
  to finish, it waited for a branch that was there. Now grep reads the whole list; a branch that is
  not there is still waited for.
- The merge, the pushes and the tag `v0.2.0` (the version `modules/cli/_package.nix` has) come after
  this commit, so their results are not here.
