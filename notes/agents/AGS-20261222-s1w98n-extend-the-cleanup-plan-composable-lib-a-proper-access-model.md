---
id: AGS-20261222-s1w98n
type: agent_session
schema_version: 1
title: "Extend the cleanup plan: composable lib, a proper access model (Cedar-shaped), the CLI as a core with extensions; five more experiments before handover"
model: claude-fable-5-2
harness: claude-code
session_id: b8862d7e-75ed-492a-8642-ec08f9fa4294
host: rogue
started: 2026-12-22T22:48+00:00
active: null              # last activity; `yajna log` moves it (ADR-0057)
finished: 2026-12-22T23:00+00:00
created_entities: [EXP-20261222-s1w9ks, RUN-20261222-s1w92h, EXP-20261222-s1waj4, RUN-20261222-s1waew, EXP-20261222-s1wat4, RUN-20261222-s1wb8d, EXP-20261222-s1wb5g, RUN-20261222-s1wbbv, EXP-20261222-s1wbqp, RUN-20261222-s1wc7a]
edited_entities: [EXP-20261222-r735pr, RUN-20261222-qkxwx3, AGS-20261222-qh4k6s]
outcome: done          # done | failed | aborted | pending
created: 2026-12-22
author: agent:claude
---

## Task
After the first draft of `docs/cleanup-plan.md` was committed, Ank asked for three more
things in it: the lib functions made simpler and composable, the weak role layer made a
proper access model, and the CLI, "a kitchen sink", given a design with the packages
beside it folded in as extensions a machine opts into, as `gh` has. He also asked
whether more experiments should run before the plan is handed to an implementer.

## What happened
Read the CLI (`cli/cmd`, `cli/internal`), the packages and every inline shell program,
and the role code. Asked Ank four questions; his answers are D13 to D17 in the plan:
accounts first with other resources later as its own phase, resting on Cedar or the
like; extensions found on `PATH`; commands grouped by audience; doctor evaluating
instead of parsing.

Five experiments, pages before probes:

- [[EXP-20261222-s1w9ks]]: the other upstream modules the fleet imports are inert alone,
  all but mac-app-util's.
- [[EXP-20261222-s1waj4]]: what today's roles grant. Admin names eight groups, ghost001
  has two; darwin gets nothing; admin plus locked keeps `wheel`.
- [[EXP-20261222-s1wat4]]: the consumer pattern works: the library's flake passed to its
  flakeModule, the consumer's nixpkgs used, comin arriving with no input in the consumer.
- [[EXP-20261222-s1wb5g]]: a model in Cedar's terms resolved in Nix agrees with the
  cedar CLI on 60 of 60 decisions, a forbid among them.
- [[EXP-20261222-s1wbqp]]: the lab's repo evaluates oppy from rogue in four minutes, and
  already differs from `old_modules/` on three settings.

The pre-review of the first draft came back during this session with eleven threads.
The second draft answers them: the secrets modules leave the default set (T1, T2); the
fleet-only features get a home in phase 2 (T3); the home-only labs' deploy groups are
spelled out, with a point for Ank (T4); the comparison tool fails on a missing root,
compares packages and refuses untracked files (T5); the configuration revision comes
from the building flake (T6); a private repository has four readers, each with a step
and an experiment (T7); a CI job tests the library with the fleet deleted (T8); six
design items gained steps (T9); the wrong facts are corrected (T10); the parity check
has a place to read oppy's data from (T11).

Rewrote `docs/cleanup-plan.md` as a second draft: findings F13 to F15, sections 4.5
(access), 4.6 (the lib in three layers) and 4.10 (the CLI), phases renumbered to eleven
(access is phase 4, the CLI phase 6), a *Later* section for access to other resources.

Decided without asking: the shell programs stay shell as extensions; the home-only labs'
groups start ungated (`ci = false`), which is what they are today; `docs/future-considerations.md`
goes, its one item being done by the access model. Each is marked in the plan.

Ank then confirmed two open points (D18: the public history stays, he rotates his
secrets later; D19: the home-only labs get their own ungated canary group) and asked for
the second draft to be committed and the pre-review's threads marked as addressed.
