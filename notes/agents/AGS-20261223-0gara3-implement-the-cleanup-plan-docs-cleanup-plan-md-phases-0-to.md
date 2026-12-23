---
id: AGS-20261223-0gara3
type: agent_session
schema_version: 1
title: Implement the cleanup plan (docs/cleanup-plan.md), phases 0 to 5, on neusis/cleanup
model: claude-opus-5-6
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-23T00:27+00:00
active: 2026-12-23T04:13+00:00
finished: 2026-12-23T04:26+00:00
created_entities: [EXP-20261223-10rmbz, RUN-20261223-10rnd5, REV-20261223-0gtxww, REV-20261223-0rtxzv, REV-20261223-10m2d7, REV-20261223-45ttrt, REV-20261223-45twfh, REV-20261223-45tyys]
edited_entities: [PRJ-0001, PHS-20261223-0gtxa8, PHS-20261223-0gtyse, PHS-20261223-0gtzw8, PHS-20261223-0gtzy8, PHS-20261223-0gv02x, PHS-20261223-0gv01t]
outcome: done             # done | failed | aborted | pending
created: 2026-12-23
author: agent:claude-neusis-cleanup
---

## Task
Implement `docs/cleanup-plan.md` (approved in [[REV-20261222-rg6ej3]]). Ank's answers before
the work, 2026-12-23: work on the branch `neusis/cleanup` and commit there without asking,
one concern per commit, one commit on `gh-pages` for the templates; never push or merge.
Run phases 0 to 5 through, stopping only for what cannot be made equal or needs a decision.
The five decisions appendix E marked proposed (`_class`, option defaults from the lab, equal
derivations, one namespace, closures) are accepted.

## What happened
- Phase 0, review [[REV-20261223-0gtxww]]. ADR-0038 to 0052 written; the three of appendix E
  that belong to rebelfleet are written there in phase 8.
- The comparison tool (`oracle.py` of [[RUN-20261222-qn161j]]) crashed on WORKTREE: git lists
  the submodule in `old_modules/` as a file. That run only compared exports. Fixed in
  `fleet-diff`, with a case.
- The plan's phase 1 lists two `.keep` files as dead. They stay: git keeps `agent-harness/agents`
  and `commands` only through them, and those directories are the defaults of `agentsDir` and
  `commandsDir`, installed in every home.
- Phases 1 to 5, reviews [[REV-20261223-0rtxzv]], [[REV-20261223-10m2d7]], [[REV-20261223-45ttrt]],
  [[REV-20261223-45twfh]], [[REV-20261223-45tyys]]. Every commit was checked by itself, as an
  exported tree: T0 for both platforms and `fleet-diff` against its parent. What each phase
  did otherwise than the plan is in its Notes.
- The pre-review of phase 1 found two ways `fleet-diff` could call different systems equal. Both
  fixed before the comparisons of phases 2 to 5.
- Asked and answered on the way: a reordered package list is accepted where it is shown to
  change nothing (ADR-0046).
- Checks that were blind to something: the links under `modules/secrets/` were broken at first
  (nothing evaluates them), the example's machine was not evaluated from a Mac, and one VM check
  did not evaluate for four commits. Each is in the phase's Notes.
- Many Nix clients evaluating at once deadlock on the daemon now and then: all at 0% CPU, waiting
  for one another's path. Stopping them and running fewer is the way out.
- `gh-pages` has two commits, 3e662c4 and a958dda, not pushed. The second needs the new layout on
  `main`, so push it right after `main`.
- The pre-reviews of phases 2 to 5 raised twenty threads. The equal comparison could see none of
  the code ones: they were about a second user, a second lab, a consumer, the next commit.
- Decided by Ank on 2026-12-23: curiosity keeps the lab's build key though it builds nothing
  remotely today (a line in its machine file); it is to become a daily driver.
- Not done, and Ank's: merging, pushing, any switch. Not run: the CI jobs added here.
