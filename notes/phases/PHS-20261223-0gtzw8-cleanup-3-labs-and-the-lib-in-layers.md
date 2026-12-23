---
id: PHS-20261223-0gtzw8
type: phase
schema_version: 1
title: "Cleanup 3: labs, and the lib in layers"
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
The lab schema of `docs/cleanup-plan.md` §4.2, the context of §4.4, the lib of §4.6, and no feature left. Plan §5, phase 3; ADR-0039, 0043, 0045.
Check after every commit: `fleet-diff` equal, T0. At the end: T1, the CI matrices before and after are the same JSON, and no lab name under `modules/` outside labs, users, fleet-only modules and fixtures.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] `flake.neusis.labs` and the derived `machines`, filled from today's registries
- [ ] The lib in three layers; outputs and checks generated from the labs; the context module
- [ ] The OCI image, the VM tests and `curiosity-live` built on `lib.modules.system`; the fixtures are one small fleet through the schema
- [ ] Each lab-wiring feature is option defaults read from the lab
- [ ] Users flattened to `bundles` and `homes`
- [ ] `registry/`, `flake.neusis.features` and `deploy.nix` gone; the workflows iterate over labs; the CLI's schema follows
- [ ] `users/ank` takes the host's name from `neusis.host.name`

## Notes
