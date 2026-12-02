---
id: PHS-20261202-s787gz
type: phase
schema_version: 1
title: Auto-updates
project: PRJ-0001
status: active
since: null               # the commit it started at: yajna phase start
until: null               # the commit it finished at: yajna phase done
created: 2026-12-02
author: agent:claude
tags: []
---

## Goal
Every host follows signed, CI-gated deploy branches through comin, unattended, with a binary cache and alerts (docs/auto-update-spec.md).

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] M1–M5, signed, gated pull updates with comin; rogue is the canary (2026-10-30)
- [ ] unattended deploys on rogue succeed end to end (activation failures of 10-30 and 11-01)
- [x] ghost001, comin on `deploy/stable` and `testing-ghost001`, enrolled through the testing branch
- [ ] M7, attic binary cache, CI pushes and hosts substitute
- [ ] M8, ntfy alerts

## Notes
Migrated from PRJ-0001's Progress by `yajna phase migrate`.
