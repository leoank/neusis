---
id: PHS-20261202-s78cs6
type: phase
schema_version: 1
title: Fleet metrics
project: PRJ-0001
status: planned
since: null               # the commit it started at: yajna phase start
until: null               # the commit it finished at: yajna phase done
created: 2026-12-02
author: agent:claude
tags: []
---

## Goal
The nodes' telemetry (anvesana monitor) kept and graphed on ghost001, a keep-list in Grafana Cloud (branch `neusis/monitoring`, anvesana ADR-0022 and ADR-0028).

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] anvesana monitor on the nodes, VictoriaMetrics, vmagent and Grafana on ghost001 (branch `neusis/monitoring`, waits on anvesana's phase 9)

## Notes
Migrated from PRJ-0001's Progress by `yajna phase migrate`.
