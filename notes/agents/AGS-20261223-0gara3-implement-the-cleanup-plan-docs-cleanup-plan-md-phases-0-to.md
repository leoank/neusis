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
active: null              # last activity; `yajna log` moves it (ADR-0057)
finished: null
created_entities: []
edited_entities: []
outcome: pending          # done | failed | aborted | pending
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
