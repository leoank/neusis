---
id: AGS-20261210-qbtpwm
type: agent_session
schema_version: 1
title: "sandhi's TUN on rogue, ghost001 and curiosity: sandhi's system modules imported, resolved on curiosity (sandhi phase 2, item 2.9)"
model: ""
harness: claude-code
session_id: 7331c2dd-e734-4411-a648-31837e8a8ebf
host: rogue
started: 2026-12-10T21:16+00:00
finished: null
created_entities: []
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-10
author: agent:claude
---

## Task
From sandhi's session (sandhi AGS-20261209-t0zw4y): the owner chose to keep sandhi's system
modules in the sandhi repo (sandhi ADR-0010) and to turn on systemd-resolved on curiosity.
Here: import them on rogue, ghost001 and curiosity, with leoank's domain in one place for
the daemon and the system, and the daemon told to use the TUN.

## What happened
The sandhi input to `38fa5c7`. `users/ank/services/sandhi.nix` now holds the domain list for
both sides and defines `features.{nixos,darwin}.sandhi` (`networking.sandhi` for ank); a new
host option `ank.host.sandhiTun` sets the daemon's `tun` (the device on Linux, the helper's
socket on darwin), on for rogue, ghost001 and curiosity only, as the lab servers and sparks
have no root for it. The three machines import `inputs.sandhi.{nixos,darwin}Modules.sandhi`
and the feature; curiosity gets `services.resolved.enable`. Tests: `test-sandhi-tun` on the
three machines, `sandhi` in the exported darwin features. T0 435/435 on both systems;
rogue, ghost001, curiosity and five homes evaluate; the systems of rogue, ghost001 and curiosity build. The full T1
stopped at `ank@karkinos`'s rekeyed saarthi token, not in this store (not this change).

## What happened
