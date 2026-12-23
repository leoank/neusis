---
id: PHS-20261223-0gv01t
type: phase
schema_version: 1
title: "Cleanup 6: the CLI"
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
The CLI of `docs/cleanup-plan.md` §4.10. Plan §5, phase 6; ADR-0049, 0051. This phase renames programs, so machines change by a list written first.
Check: `fleet-diff --expect`, T0, T1, the scaffold test; on rogue, after Ank switches, `neusis` lists the extensions of what rogue runs.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] The dispatcher and the three Go programs
- [ ] The shell programs as extensions; `update promote` with a gate per group and keys qualified by lab
- [ ] `neusis access`
- [ ] `neusis test`, with `--changed` and `--checks`; the heavy groups made lighter
- [ ] doctor evaluates
- [ ] Scaffolds on the new schema, evaluated in CI
- [ ] The fleet's names out of the CLI; the release builds the core
- [ ] Left from phase 1: the `flake` kind of `neusis add feature` and its template, `schema.json` and `extract.nix` on the schema as it is, the comment in `internal/cloud/cloud.go` that names `docs/cloud-terranix-spec.md` (now `docs/history/`)

## Notes
