---
id: AGS-20261223-09kz22
type: agent_session
schema_version: 1
title: "Before the cleanup starts: make sure every neusis branch is merged into main, including what is on curiosity and not yet pushed"
model: claude-fable-5-2
harness: claude-code
session_id: b8862d7e-75ed-492a-8642-ec08f9fa4294
host: rogue
started: 2026-12-23T00:16+00:00
active: null              # last activity; `yajna log` moves it (ADR-0057)
finished: 2026-12-23T00:19+00:00
created_entities: []
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-23
author: agent:claude
---

## Task
Ank had approved what waited on him except the branch merges, and asked that everything
be merged before the cleanup's implementation starts, so that no conflict appears
later: look at the branches, ssh into curiosity and check the neusis branches there,
push what is not pushed, and merge into `main`.

## What happened
Read only, apart from `git fetch` here and on curiosity. Nothing needed pushing or
merging.

- **origin.** Every branch but `gh-pages` (its own history) is contained in
  `origin/main`: `auto/update-inputs`, the three `deploy/*`, the ten `testing-*`,
  `neusis/curiosity`, `neusis/curiosity-backup`, `v1`.
- **curiosity** (`~/workspace/repos/leoank/neusis`, a bare repo with two worktrees).
  Both worktrees are clean, there is no stash, and no local branch has a commit that is
  not on a remote ref or not in `origin/main`. Two branches exist only there by name,
  `neusis/curiosity-linux` and `neusis/curiosity-eduroam`; their tips are in
  `origin/main`. Its `main` worktree is checked out on `neusis/curiosity-backup`, one
  commit behind `origin/main`, and its local `main` branch is nine behind: stale, not
  diverged.
- **The two branch reviews** still in Ank's inbox, [[REV-20261202-jv6te8]]
  (`neusis/lgspark-nix`) and [[REV-20261203-hq26f8]] (`neusis/curiosity-linux`): the head
  each records is already an ancestor of `main`. The code is merged; what is open is the
  review page, and `yajna review approve` and `merge` are a human's. `neusis/lgspark-nix`
  exists as a branch neither here, nor on origin, nor on curiosity.
- **rogue.** `main` is 17 commits ahead of `origin/main` (the cleanup plan and its
  notebook pages, docs and notes only), and the working tree holds 60 modified files
  that are Ank's approvals of this evening (ADR statuses, signed experiments, three
  reviews), uncommitted. Left alone.

Not looked at: neusis checkouts on ghost001, the sparks and the cslab servers; Ank
named curiosity.
