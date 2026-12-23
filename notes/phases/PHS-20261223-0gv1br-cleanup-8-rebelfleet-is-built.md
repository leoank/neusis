---
id: PHS-20261223-0gv1br
type: phase
schema_version: 1
title: "Cleanup 8: rebelfleet is built"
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
rebelfleet's `main` builds the same fleet, and no machine follows it yet. `docs/cleanup-plan.md` §5, phase 8; ADR-0038.
Check: T0 and T1 in rebelfleet; `fleet-diff` between the two exports with an expected list Ank has read.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] Ank: rename `master` to `v1`, make the repository private, create an empty `main`
- [ ] The experiments of plan §6 this phase names
- [ ] The repository scaffolded by `neusis repo init`, with its inputs and neusis's following them
- [ ] `fleet/` copied, the deploy branches per lab, the `canary` groups of cslab and lmb
- [ ] Its notebook, runbooks, ADRs and `AGENTS.md`
- [ ] Secrets, cloud stacks and their state
- [ ] CI on self-hosted runners
- [ ] The four readers of a private repository

## Notes
