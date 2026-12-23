---
id: AGS-20261223-03nxpr
type: agent_session
schema_version: 1
title: "Third pre-review pass on the cleanup plan before handover: fix what it raises and commit"
model: claude-fable-5-2
harness: claude-code
session_id: b8862d7e-75ed-492a-8642-ec08f9fa4294
host: rogue
started: 2026-12-23T00:06+00:00
active: null              # last activity; `yajna log` moves it (ADR-0057)
finished: 2026-12-23T00:08+00:00
created_entities: [EXP-20261223-03nxx8, RUN-20261223-03nypn]
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-23
author: agent:claude
---

## Task
Ank asked for a third pre-review pass on `docs/cleanup-plan.md` before he hands it to an
implementer, and then a commit.

## What happened
Sent [[REV-20261222-rg6ej3]] back to the pre-reviewer with what had been added since its
second pass (the harness design, a capability grown in a fleet, the instruction files,
two experiments). It resolved T12 to T14 and raised three threads.

- T15: `AGENTS.md` here would be wrong from phase 2 on and corrected only in phase 10,
  though every agent is told to follow it. Now a rule for the implementer: a phase
  corrects the lines it makes false.
- T16: the check on moving a capability into the library, equal derivations in the
  fleet, was a prediction with unstated conditions. Ran [[EXP-20261223-03nxx8]]: equal
  when the library's nixpkgs follows the fleet's, different on its own pin. Section 4.15
  states the condition and bumps the fleet in two commits; phase 8 gains a step making
  neusis's inputs follow rebelfleet's, which the comparison there needs as well.
- T17: `seededBuilders` is used by two machine tests, so it stays a helper
  (`t.builds.seeded`); two checks that fit no kind are `run-`; the helpers of phase 3 and
  the example's test run are said to use today's harness until `t` and `neusis test`
  exist. The header no longer says "second draft".

The experiment's first script could not tell its cases apart (a bare shell script is the
same derivation under both nixpkgs pins); the recorded one wraps `hello`.
