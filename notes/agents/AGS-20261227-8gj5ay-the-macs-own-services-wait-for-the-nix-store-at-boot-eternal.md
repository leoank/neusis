---
id: AGS-20261227-8gj5ay
type: agent_session
schema_version: 1
title: "The Macs' own services wait for the Nix store at boot: eternal-terminal, anvesana's monitor and sandhi's helper"
model: claude-opus-5-6
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-27T07:45+00:00
active: 2026-12-27T07:45+00:00
finished: 2026-12-27T08:01+00:00
created_entities: ["[[REV-20261227-8ssps8]]"]
edited_entities: []
outcome: done             # done | failed | aborted | pending
created: 2026-12-27
author: agent:claude-neusis-boot-services
---

## Task

Ank: fix the services on rogue that did not come up after the restart of 2026-12-27, on a branch, so that
they wait for the Nix disk at boot.

## What happened

- Four launchd daemons ended with `EX_CONFIG` (78) at the 05:18 boot and were not started again, two and a
  half hours on: `eternal-terminal`, `anvesana-monitor`, `sandhi-helper` and
  `org.neusis.tailscale-autoconnect`. Each names a program in `/nix/store`, a volume that is mounted after
  launchd starts them.
- nix-darwin's own `command` and `script` run `/bin/wait4path /nix/store` first; a job that sets
  `ProgramArguments` itself does not get that. These four do now. The first two are upstream's modules, so
  the wait is put before their arguments (`mkBefore`); sandhi's is in rebelfleet.
- The fourth was found by evaluating every daemon of rogue and omac for a program in the store, not by the
  list of failed `org.nixos.*` jobs. With both branches none is left.
- Not tried at a real boot.
- rogue's Nix database listed 22 paths that were not on disk, most likely a garbage collection the restart
  cut off; evaluations failed with "store path does not exist". `nix-store --verify` dropped them.
