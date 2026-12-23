---
id: PHS-20261223-0gtyse
type: phase
schema_version: 1
title: "Cleanup 2: modules made uniform"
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
Rules M1 to M5 of `docs/cleanup-plan.md` §4.3 hold, and machine files hold no neusis imports. Plan §5, phase 2; ADR-0041, 0044, 0045, 0047, 0048.
Check after every commit: `fleet-diff` equal, T0. At the end: T1, and the inert test for all three classes.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] Experiment: do the upstream modules stay inert when all are imported together, beside the neusis modules that configure them (plan §6)
- [ ] System modules on `_class`, importing their upstream module, under `neusis.<capability>`
- [ ] Generic features are modules with an `enable`; the font, the keyboard remap and the darwin aggregator are lines in rogue's file
- [ ] Fleet-only features are modules with an `enable`, listed in `flake.neusis.modules`; the metrics features join the library
- [ ] Home modules: `secrets` has an `enable`, the shared option declarations are merged, the umbrellas import their tools from files
- [ ] `<class>Modules.default`, the inert test, and the builders importing both
- [ ] No `inputs` or `outputs` specialArgs

## Notes
