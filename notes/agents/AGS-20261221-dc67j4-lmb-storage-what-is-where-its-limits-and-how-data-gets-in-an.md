---
id: AGS-20261221-dc67j4
type: agent_session
schema_version: 1
title: "LMB storage: what is where, its limits, and how data gets in and out, from Scientific Computing's pages, for neusis"
model: claude-opus-5-5
harness: claude-code
session_id: dd19f2b9-9049-468a-90f4-cca36fb4e07c
host: rogue
started: 2026-12-21T12:10+00:00
finished: 2026-12-21T12:20+00:00
created_entities: [EXP-20261221-dh6e6d, RUN-20261221-dh715y, RUN-20261221-dzptv4, RUN-20261221-ecmzca]
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-21
author: agent:claude
---

## Task

Read Scientific Computing's pages on data storage and access: what is available where, with
what limits (quota, local SSD, flash, hot, nearline), and how data gets in and out. Record it
in neusis for later work.

## What happened

- Read the data-storage, storage best practices, home quota, Istore (and its snapshots),
  cluster, ssh/x2go, SSH tunnels, 2FA, Globus, anonymous FTP, web proxy, Pipods, hard-drive
  server, unix groups, leaving and FAQ pages.
- Checked which areas are mounted on lgspark1/3/4/5 and hex. The sparks have only home, Ceph
  and flash (`/scratch` on lgspark1 alone); hex has teraraid, Istore, `/atg_import` and
  `/ftp/pub` too. The page's Ceph backup paths don't exist on hex; `/ceph.backup` holds group
  backups only. `/public/com/cephusage.sh` is missing; `cdu -q` replaces it.
- Rewrote the Storage section of `docs/lmb/compute.md`: tiers, the areas with their limits, a
  mount matrix, and getting data in and out (atg, Globus, rsync, sshfs, FTP, Nextcloud, SMB,
  drives and Pipods, leaving).
- Proposed the neusis wiring; Ank chose all five, 1 and 3 first. Noted as `LMB storage 1-5` in
  `notes/tasks.md`.
- 1: EXP-20261221-dh6e6d / RUN-20261221-dh715y. cephfs2 is routed and mounts; added as
  `lmb-cephfs2` on rogue with a test. istore and nfs1 have no route: blocked on Ank adding
  them on bbaum-pc-5, and on a teraraid directory.
- 3: globus-cli in ank's rogue home, from unstable (stable's fails its runtime-deps check on
  jmespath), with a test. T0 466/466; rogue's system builds.
- Ank chose teraraid3 (`/teraraid3/kumar` made on hex) and asked for the routes. bbaum-pc-5
  now advertises istore and nfs1 (`ts-routes.ps1 -Add`), synced with `neusis-ts-routes`.
  RUN-20261221-dzptv4: teraraid3 mounts; added as `lmb-teraraid` with a test (T0 467/467).
  Istore's name rotates over three nodes; Ank declined routing them all; the addresses are
  in a note outside the repo. Experiment concluded as a draft.
- Then Ank asked for all three Istore nodes: routed and synced (19 routes);
  RUN-20261221-ecmzca mounted `science-data-home` three times out of three. Added as
  `lmb-istore` with a test.
- 2: `~/.ssh/config.d/lmb-atg` from ank's rogue home (`atg`, `hex-atg`, `hal-atg`,
  `max-atg`; ControlMaster for ten minutes) and an `Include` line at the top of rogue's
  hand-written `~/.ssh/config`. atg answers but offers only password and keyboard-interactive.
- 4: `lmb-quota` and `quota` in every spark's home. `cdu` printed nothing on a spark: no
  `getfattr` there; nixpkgs' attr reads Ceph's xattrs through proot (checked on lgspark4).
  T0 470/470.
