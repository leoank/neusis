---
id: PHS-20261223-0gtzy8
type: phase
schema_version: 1
title: "Cleanup 4: access"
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
The access model of `docs/cleanup-plan.md` §4.5, with today's accounts coming out of it unchanged. Plan §5, phase 4; ADR-0042.
Check: `fleet-diff` equal, or differing by exactly the group names a machine lacks; T0, T1, the Cedar check.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] The permission catalogue, with the accounts module's permissions and `nix-trusted`
- [ ] `labs.<lab>.access`, `lib.access.decide` and `matrix`, the schema errors and the invariants
- [ ] Accounts built from decisions
- [ ] Today's fleet expressed in it; the four role lists and the role table gone
- [ ] The Cedar check, and a pinned matrix for the fixtures
- [ ] Fixtures for the cases EXP-20261222-s1waj4 found unhandled

## Notes
