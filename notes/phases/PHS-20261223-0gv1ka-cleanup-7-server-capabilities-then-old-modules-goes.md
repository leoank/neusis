---
id: PHS-20261223-0gv1ka
type: phase
schema_version: 1
title: "Cleanup 7: server capabilities, then old_modules goes"
project: PRJ-0001
status: planned           # planned | active | done | abandoned
since: null               # the commit it started at: yajna phase start
until: null               # the commit it finished at: yajna phase done
commits: []               # its work besides commits that change this page: yajna phase claim
created: 2026-12-23
author: agent:claude-neusis-cleanup
tags: []
---

## Goal
A server like oppy can be configured from the library alone; then `old_modules/` goes. `docs/cleanup-plan.md` §5, phase 7, and appendix C; ADR-0050.
Check: T0, T1, the VM tests; `fleet-diff` equal; the parity table reviewed by Ank.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] The seventeen capabilities of appendix C, each with its decision from Ank where it is marked
- [ ] `examples/lab-server`, evaluated by a check
- [ ] The parity table against the lab's oppy, as an experiment
- [ ] `old_modules/` and `.gitmodules` removed, with Ank's go-ahead

## Notes
