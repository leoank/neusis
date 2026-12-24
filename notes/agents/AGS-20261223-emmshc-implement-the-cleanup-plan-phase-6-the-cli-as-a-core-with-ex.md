---
id: AGS-20261223-emmshc
type: agent_session
schema_version: 1
title: "Implement the cleanup plan, phase 6: the CLI as a core with extensions, the test runner, doctor, the scaffolds"
model: ""
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-23T13:19+00:00
active: 2026-12-23T16:09+00:00
finished: 2026-12-23T16:27+00:00
created_entities: [REV-20261223-emmvjs]
edited_entities: [PHS-20261223-0gv01t]
outcome: done             # done | failed | aborted | pending
created: 2026-12-23
author: agent:claude-neusis-cleanup-cli
---

## Task
Phase 6 of `docs/cleanup-plan.md` (PHS-20261223-0gv01t), after phases 0 to 5 were approved and
merged (51f7157), by the same rules: commits on this branch, no merge, push or switch.

## What happened
- The seven steps landed one after the other, each compared with the one before by `fleet-diff`.
- Otherwise than the plan, each in the phase's Notes: `neusis-ts` as one package for the system
  and the home; a leading group waits for the builds of those that trail it; `--changed` picks the
  whole fleet for a file of the fleet's; templates in a directory with a generation.
- Tests that caught something: macOS lost `neusis.cli.enable` to a `//` in auto-update; the made-up
  fleets had homes on machines that were not theirs; the scaffold's `flake.nix` was not what
  `write-flake` writes.
- `gh-pages`: one commit, not pushed.
- Main's pipeline waits for a macOS runner: rogue's build was cancelled for want of one in the
  push's run and again when re-run at Ank's word; a second re-run was asked for. Until one builds,
  canary is held.
- Not done, and Ank's: approving, merging, pushing, any switch, the CLI's release tag. Not run: the
  changed workflows.
