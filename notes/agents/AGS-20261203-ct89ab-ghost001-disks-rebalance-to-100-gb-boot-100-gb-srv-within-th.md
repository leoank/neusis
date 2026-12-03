---
id: AGS-20261203-ct89ab
type: agent_session
schema_version: 1
title: "ghost001 disks: rebalance to 100 GB boot + 100 GB /srv within the OCI free tier"
model: ""
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-03T11:40+00:00
finished: null
created_entities: [EXP-20261203-ct89yt, RUN-20261203-ctg3xq]
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-03
author: agent:claude
---

## Task

ghost001's 50 GB root (store) kept filling while its 150 GB /srv held 1.8 GB. Rebalance to
100 GB boot + 100 GB /srv inside the OCI Always Free 200 GB, through the oci-anklab stack.

## What happened

- [[EXP-20261203-ct89yt]] set up first; [[RUN-20261203-ctg3xq]] a read-only plan at 100/100:
  the boot volume grows in place, the data volume's decrease also plans in place (OCI volumes
  only grow), so /srv had to move to a new volume.
- Migration the same day (details on the run): state rm of the old data volume, apply of a
  new 100 GB one, `srv-migrate.sh` (by the author, sudo) copied /srv and swapped labels;
  apply of the 100 GB boot volume in place; `boot-grow.sh` (by the author) grew sda2 online.
  Root 99 G, 38% used; /srv 98 G on the new volume.
- Code: `modules/infra/oci-anklab.nix` sizes and test, ghost001's comments; the encrypted
  state committed.
- Left: delete the old 150 GB volume once the author approves; the experiment's conclusion is
  a draft for the author.
