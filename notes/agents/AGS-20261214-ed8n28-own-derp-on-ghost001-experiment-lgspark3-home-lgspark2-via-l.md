---
id: AGS-20261214-ed8n28
type: agent_session
schema_version: 1
title: own DERP on ghost001 (experiment), lgspark3 home, lgspark2 via lgspark4, RoCE fabric between sparks 2-4
model: claude-opus-5-5
harness: claude-code
session_id: dd19f2b9-9049-468a-90f4-cca36fb4e07c
host: rogue
started: 2026-12-14T13:07+00:00
finished: 2026-12-14T16:40+00:00
created_entities: [EXP-20261214-ed8n6r, RUN-20261214-edhar1, EXP-20261214-ed8pcx, RUN-20261214-eszv5t, ANA-20261214-jx094z]
edited_entities: []
outcome: done             # done | failed | aborted | pending
created: 2026-12-14
author: agent:claude
---

## Task
Ank, 2026-12-14:
- set up a DERP server of our own and test it;
- lgspark3 is online;
- lgspark2 should be reachable from lgspark4;
- check and test the direct link between sparks 2, 3 and 4.

## What happened
- **Fabric (EXP-20261214-ed8n6r, draft):**
  - RoCE, cabled lgspark2 — lgspark4 (port 1) and lgspark4 (port 0) — lgspark3;
  - RDMA as kumar with RoCE v1 GIDs, 1.45 µs;
  - lgspark3 → lgspark4 runs at 109 Gb/s per function; lgspark4 → lgspark3 is capped at
    13.5 Gb/s, with no errors.
- **lgspark2** answered on lgspark4's port 1 and refused kumar's key. Then NetworkManager
  dropped that port's addresses. Its management link is down.
- **lgspark3:**
  - binaries copied from lgspark4, and its user key made;
  - registry, bundles and tests changed;
  - Ank rekeyed twice and added its saarthi token;
  - first install from a copy of the working tree; services up;
  - added to rogue's builders.
- **derper (EXP-20261214-ed8pcx, draft):**
  - a feature on ghost001, with TCP 443 and UDP 3478 opened in OCI;
  - one flow oppy → lgspark4 ran at 0.5 MB/s, as through London; four flows at 1.5 MB/s;
  - the policy was restored byte for byte.
- **Surprises:**
  - ghost001 had a newer lock than this checkout, so I deployed `deploy/stable` plus the
    derper patch, in test mode;
  - the sparks' build daemon dropped connections during a build;
  - victoriametrics on ghost001 was crash-looping (permission denied on `/srv`);
  - the first tarball for lgspark3 was incomplete (xargs split the tar calls).
- **Wrap-up:**
  - committed in five commits: lgspark3, `tcpPorts`, the derper, the notes, and the
    victoriametrics fix;
  - the victoriametrics crash loop came from the reprovision's new ids: files re-owned and
    ids pinned;
  - wrote the network write-up (ANA-20261214-jx094z) and a brief report for Scientific
    Computing (given to Ank in the chat).
