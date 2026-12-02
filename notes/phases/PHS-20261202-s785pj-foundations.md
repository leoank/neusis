---
id: PHS-20261202-s785pj
type: phase
schema_version: 1
title: Foundations
project: PRJ-0001
status: active
since: null               # the commit it started at: yajna phase start
until: null               # the commit it finished at: yajna phase done
created: 2026-12-02
author: agent:claude
tags: []
---

## Goal
The flake as it is now: the dendritic port of v1, 26.05, the test ladder, the yajna notebook, a fleet of only the machines in use, and a worktree layout for parallel work.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] dendritic port: the v1 tree archived to `old_modules/`, the flake-parts tree live under `modules/` (2026-10-06)
- [x] nixpkgs / nix-darwin / home-manager 26.05 (2026-10-06)
- [x] test ladder T0–T3: nix-unit suite, flake checks, NixOS VM tests, CI (2026-10-06)
- [x] yajna notebook for neusis (2026-11-03)
- [ ] worktree reorganisation: rework `main`, then start parallel work in fresh worktrees from it
- [x] darwin001, the age secret that fails T1 (`path … darwin001 is not valid`), or its removal from the repo (removed with the kumarank user, 2026-12-01)

## Notes
Migrated from PRJ-0001's Progress by `yajna phase migrate`.
