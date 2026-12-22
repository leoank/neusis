---
id: AGS-20261222-sxjjt2
type: agent_session
schema_version: 1
title: "Add to the cleanup plan: a capability grown in a fleet and upstreamed (the harness exported to consumers, fleet capabilities in the library's shape, an upstream procedure)"
model: claude-fable-5-2
harness: claude-code
session_id: b8862d7e-75ed-492a-8642-ec08f9fa4294
host: rogue
started: 2026-12-22T23:35+00:00
active: null              # last activity; `yajna log` moves it (ADR-0057)
finished: 2026-12-22T23:52+00:00
created_entities: [EXP-20261222-sxjjm0, RUN-20261222-sxjk5j]
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-22
author: agent:claude
---

## Task
Ank asked whether, under the plan, a capability can be developed in a fleet repo first
and then upstreamed into neusis. The answer was "mostly, as a side effect", with three
gaps, and he asked for the three to be added to `docs/cleanup-plan.md`: the test harness
given to consumers, fleet capabilities written in the library's shape and namespace, and
a written procedure for the move.

## What happened
The first addition rested on something untried, so it got an experiment before it went
into the plan: [[EXP-20261222-sxjjm0]], a stand-in harness handed to a consumer as a
flakeModule taking the library's flake. The consumer's own case passed on its own
nixpkgs, and the inert case passed for an enable-gated module and failed for one that
acts on import.

In the plan: D20; `flakeModules.testing` in 4.9, with `examples/minimal` carrying a
capability and a test of its own so the harness in a consumer runs on every commit; a
new section 4.15 (two kinds of fleet module, the library's shape and rules from the
first commit, what a fleet capability has and cannot do, developing the two repos
together, the move and its check by equal derivations); steps in phases 2, 5, 8 and 10;
an ADR row.

Decided without asking: a fleet capability cannot add a field to the lab's schema (it
takes its data as options, and the library adds a field when it moves); `neusis.<name>`
is for modules that follow the library's rules wherever they live, marked proposed.
The harness's own design followed at once, in [[AGS-20261222-szef76]].
