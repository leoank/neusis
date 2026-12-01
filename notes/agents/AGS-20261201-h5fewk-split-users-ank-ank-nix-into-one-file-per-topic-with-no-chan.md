---
id: AGS-20261201-h5fewk
type: agent_session
schema_version: 1
title: Split users/ank/ank.nix into one file per topic, with no change to any home or system
model: "claude-opus-5-5"
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-01T15:37+00:00
finished: null
created_entities: []
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-01
author: agent:claude
---

## Task
Ank asked to refactor `modules/users/ank/ank.nix` (759 lines) into manageable parts.

## What happened
- Split it by topic, like the files already beside it (sandhi.nix, mail.nix): yajna.nix,
  neusis-tools.nix (kalam-ide, neusis-cli), agent-harness.nix, terminal-life.nix, desktop.nix
  (darwin-tools, browsers), secrets.nix, saarthi.nix (the three saarthi nodes), curiosity.nix
  (secrets-curiosity, git signing, GitHub ssh, gh), server.nix. ank.nix keeps the neusisOS
  user and machineToBundlesMap. Bundle bodies moved verbatim; nixfmt-clean.
- Checked against a dirty-tree baseline: every home, both NixOS systems and curiosity-live
  keep their drvPaths. The darwin systems differ only where the kanata module refers to
  `custom.kbd` and the signing certificate through the whole flake source (nix-diff), so any
  commit changes them; pre-existing, not from this split. T0 368/368 on both sets.
