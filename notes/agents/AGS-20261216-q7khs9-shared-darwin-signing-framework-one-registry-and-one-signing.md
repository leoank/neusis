---
id: AGS-20261216-q7khs9
type: agent_session
schema_version: 1
title: "shared darwin signing framework: one registry and one signing job per scope; kanata, comin, saarthi, deskflow migrated; sandhi signed"
model: claude-opus-5-5
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-16T21:09+00:00
finished: 2026-12-16T21:30+00:00
created_entities: []
edited_entities: [PHS-20261202-s78a0m]
outcome: done             # done | failed | aborted | pending
created: 2026-12-16
author: agent:claude
---

## Task
ank saw frequent "Verifying…" windows on rogue and asked why; then asked for kanata's signing
to be checked, sandhi to stop asking for Local Network on every change, and a shared framework
for signing the programs (and later the apps) that must keep their grants, instead of a job
per program.

## What happened
- The windows were Gatekeeper scans of new binaries (cargo test builds of saarthi), shown
  because kitty, where the shells run, was not in Developer Tools; ank added it.
- kanata has not changed since it was signed on 2026-11-27, so its grant surviving a rebuild
  is still unshown.
- Built the registry and one job per scope (ADR-0033, proposed): `agnosticModules/signing.nix`,
  `homeModules/signing.nix`, `mkJobScript` and `programModule` in `lib/darwin-signing.nix`;
  kanata, comin, saarthi's node and deskflow-core moved onto it; sandhi signed as
  `dev.leoank.sandhi`. Tests in the mirrored files; docs/darwin-signing.md and
  architecture.md updated; the phase page has three new items.
- T0 457/457 (darwin and x86_64-linux), rogue's system builds, the job scripts parse. T1
  fails only on the ghost001 rekeyed-path error that was there before.
- Not committed and not switched: both are ank's. App bundles (kitty) are next, after an
  experiment.
