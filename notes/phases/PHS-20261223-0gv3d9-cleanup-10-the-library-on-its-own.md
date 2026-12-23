---
id: PHS-20261223-0gv3d9
type: phase
schema_version: 1
title: "Cleanup 10: the library on its own"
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
A newcomer, human or agent, can use and change neusis from its docs. `docs/cleanup-plan.md` §5, phase 10.
Check: T0, T1, the scaffold test; a fresh agent given only the docs says where a capability goes and how to test it.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] Docs by appendix D, with one description of the layout
- [ ] `docs/architecture.md` describes the design; the superseded ADRs say so
- [ ] CI is the library's only
- [ ] What rebelfleet had to work around is fixed or written down
- [ ] The tutorial *Growing a capability*
- [ ] The three instruction files agents read, checked line by line

## Notes
