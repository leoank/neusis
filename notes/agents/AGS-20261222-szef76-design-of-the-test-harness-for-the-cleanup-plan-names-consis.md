---
id: AGS-20261222-szef76
type: agent_session
schema_version: 1
title: "Design of the test harness for the cleanup plan: names, consistency, running only the tests related to a change, simplification"
model: claude-fable-5-2
harness: claude-code
session_id: b8862d7e-75ed-492a-8642-ec08f9fa4294
host: rogue
started: 2026-12-22T23:39+00:00
active: null              # last activity; `yajna log` moves it (ADR-0057)
finished: 2026-12-22T23:52+00:00
created_entities: [EXP-20261222-szeftz, RUN-20261222-szef7y]
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-22
author: agent:claude
---

## Task
While the harness was being given to consumers, Ank asked for its design to be thought
through as well: names that could be renamed or made consistent, a way to run only the
tests related to a change, and cleanup and simplification of the harness's code.

## What happened
Read the harness, its test, the fixtures, the checks glue and the runner, and surveyed
how the 114 test files use them (group names against file names, helper use, check
names). [[EXP-20261222-szeftz]] answered the two things selection rests on: the module
system gives each group's defining file (111 of 111), and a run costs 1.8 s before its
first case against 95.5 s for everything, with a few heavy groups. A probe confirmed
nix-unit takes a path as a group name.

Asked Ank four questions; his answers are D21 to D24: a test file is its cases, with the
group named by path; `--changed` selects eval tests by directory plus mentions; the
runner is `neusis test`, selecting checks exactly by derivation; one naming scheme for
helpers and checks.

In the plan: finding F16, section 4.14 (the test file's shape, the helpers' one shape,
the check kinds, the runner and its flags, what `--changed` selects and why it is a help
for the loop and not a replacement for the full run, the harness in a consumer, the
heavy groups), steps in phases 3, 5 and 6, appendix B and E rows.

Decided without asking: the harness work is folded into phases 3, 5 and 6 so the phases
keep their numbers; each test file is rewritten once, in a second commit after its move;
the check kinds `stack` and `run`.

Ank then asked for this round to be committed and added one more thing (D25): at the end
of the migration the three files agents read are brought up to date, `AGENTS.md` here,
`AGENTS.md` in rebelfleet, and the guidelines file the agent-harness capability
installs. In the plan it is phase 10 step 6, with first versions of the last two in
phases 8 and 9: the guidelines file tells an agent to change "the neusis checkout",
which is wrong on every machine from the cutover on, so it cannot wait for the end.
