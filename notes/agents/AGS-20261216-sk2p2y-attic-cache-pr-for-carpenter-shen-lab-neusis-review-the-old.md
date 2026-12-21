---
id: AGS-20261216-sk2p2y
type: agent_session
schema_version: 1
title: "attic cache PR for carpenter-shen-lab/neusis: review the old setup guide, test atticd on the lab nixpkgs, send a short PR"
model: claude-opus-5-5
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-16T23:17+00:00
finished: 2026-12-16T23:45+00:00
created_entities: [EXP-20261216-sk2qgz, RUN-20261216-snrrjr]
edited_entities: []
outcome: done             # done | failed | aborted | pending
created: 2026-12-16
author: agent:claude
---

## Task
The lab's maintainer will accept the attic cache (ADR-0014). Review what we wrote
(`docs/attic-cache-setup.md`), make sure it works, and send a short PR to
carpenter-shen-lab/neusis.

## What happened
- Review against the lab repo today: the port must go in `server-hardening.nix` (its
  `tailscale0` ports are `mkForce`d); the tailnet is `runxi-shen.github`; spirit's `/` has
  1.6 TB free, so no bind mount; the manual secret became a first-start one-shot.
- [[EXP-20261216-sk2qgz]] / [[RUN-20261216-snrrjr]]: on the lab's nixpkgs the change evaluates
  and config-checks, and a 3-node VM pushes and substitutes with only the cache key. Draft
  conclusion for Ank.
- Sent: https://github.com/carpenter-shen-lab/neusis/pull/15 (branch `leoank:ank/attic-cache`,
  9bec425). Next, after the maintainer's token: create the `neusis` cache, make it public, add
  it as a substituter; the setup guide wants updating.
