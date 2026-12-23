---
id: PHS-20261223-0gv2y7
type: phase
schema_version: 1
title: "Cleanup 9: cutover"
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
Every machine and home follows rebelfleet. `docs/cleanup-plan.md` §5, phase 9. Ank runs every command.
Check: each host's follower reports the rebelfleet commit; neusis passes T0 and T1 with the fleet gone.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] The runbook, and the deploy branches created
- [ ] Ank: rogue switched and checked
- [ ] Ank: curiosity, ghost001 and the standalone homes switched and checked
- [ ] Ank: a week of soak
- [ ] The fleet removed from neusis; Ank deletes the old branches
- [ ] The list of published secrets for Ank's rotation

## Notes
