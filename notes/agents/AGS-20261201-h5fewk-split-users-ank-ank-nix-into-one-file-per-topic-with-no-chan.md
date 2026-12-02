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
- Then, as Ank asked: kanata's source-tree paths fixed (06af9ba); ank's files grouped into
  shell/, dev/, services/, desktop/, mail/, keys/ (6316e64; outputs unchanged but for the
  generated aerc config's comment naming mail.nix's new path).
- Merged the per-host bundles: `ank.host` (host.nix: name, where secrets come from, whether
  the saarthi hub runs here) set by hosts/{rogue,curiosity,ghost001}.nix; one saarthi-node,
  sandhi and nitya-node bundle each, their home secrets in saarthi-node-secrets and
  sandhi-secrets (an `age` definition cannot be made conditional on the option existing
  without recursing on darwin, so they are separate bundles that only home-secret machines
  get). curiosity's identity bundles folded into hosts/curiosity.nix. The map is
  `everywhere ++ homeSecrets ++ [host …]`.
- Check: every home has the same package set and files; only home.packages' order changed
  (bundle import order), which changes home-manager-path and what derives from it. T0
  368/368 on both sets.

