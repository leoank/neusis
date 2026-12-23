---
id: PHS-20261223-0gv02x
type: phase
schema_version: 1
title: "Cleanup 5: layout, and the fleet staged apart"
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
The tree of `docs/cleanup-plan.md` §4.7, and the fleet separated inside this repository so that leaving is a copy. Plan §5, phase 5; ADR-0040, 0048, 0051.
Check after every commit: `fleet-diff` equal, T0. At the end: T1, the example check, the library-alone job, M6's grep.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] The harness: the flake-level `tests` option, the context, groups named by path
- [ ] The library in capability directories, tests beside sources and in the cases-only shape
- [ ] The fleet in a second import root, `fleet/`
- [ ] Personal defaults out of library modules; library-shaped code out of the fleet
- [ ] `flakeModules` take the neusis flake as an argument, `flakeModules.testing` among them; `examples/minimal` evaluated and tested in CI
- [ ] The M6 test and the library-alone job
- [ ] The checks renamed to one scheme, with the workflows that read them

## Notes
