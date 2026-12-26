---
id: AGS-20261226-6m9hry
type: agent_session
schema_version: 1
title: Patch deskflow against the deadlock that leaves a server swallowing all input, and open a PR
model: claude-opus-5-6
harness: claude-code
session_id: 1e274ba2-1f41-40de-8560-e6874ec582d4
host: rogue
started: 2026-12-26T06:02+00:00
active: 2026-12-26T06:13+00:00
finished: 2026-12-26T06:13+00:00
created_entities: ["[[REV-20261226-6m9h6b]]"]
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-26
author: agent:claude
---

## Task

Ank: rogue took no clicks, gestures or keys, while its sessions and ssh worked; then "check if a newer
Deskflow fixes the deadlock", then "make the patch and open a PR on the neusis repo". Ank merges.

## What happened

- The deskflow server had handed the input to its client, the connection stopped answering, and closing
  it deadlocked: `SecureSocket::freeSSL` held the TLS lock and waited for the socket thread, which waited
  for that lock in `secureWrite` (from a `sample` of the process). The server never took the input back,
  and its event tap went on swallowing everything. Restarting the service freed it.
- Upstream has the same report (deskflow#10121, and #10137 for a client) and the fix (deskflow#10210,
  c1b19244a, merged 2026-10-21). No release has it: 1.27.0 is the latest, in nixpkgs too.
- The module's default package now takes that commit as a patch, up to 1.27.0, on both platforms. The
  pre-release was not taken: it brings 38 commits for one that is needed.
- The deadlock is a race and was not reproduced, so the patch is shown to be applied and to build, not
  to end the hang.
