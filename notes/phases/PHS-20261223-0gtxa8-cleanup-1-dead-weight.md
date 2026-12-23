---
id: PHS-20261223-0gtxa8
type: phase
schema_version: 1
title: "Cleanup 1: dead weight"
project: PRJ-0001
status: done
since: 894cc99ccc573d7f3cf7535fe8e9765191325168
until: 2eeed13dd5ff7ae64ca0d52e8043d5a2af91510b
commits: [c09f8f5f0acbf2c94e932c86ce4868ddbe708017, 104201fd9a6931de3bca0f5fd519c4ac012b5975, d0295b949baa03c19063fcc4268739c73cc0b52f, 5a2b06aad0bafad70294491b4c2532b7fbf5000f, 3aa8db523d6d11d013668fdb25efd7f64dfa223e, dabfa012eea4c13901e58b3121faf3aca89f41f1, 8285eb52c6fb06e90e1def85f6fa080573b6b459, d1cb8d0a917841e8cb06a310efcae7b4fd041163]
created: 2026-12-23
author: agent:claude-neusis-cleanup
tags: []
---

## Goal
Nothing unused is left in the tree, and nothing changes. `docs/cleanup-plan.md` §5, phase 1.
Check: `fleet-diff` equal, T0, T1; the nix-unit count (474 at the start) falls only with a reason per case.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] `lib/utils.nix` and the user-builder aliases removed, with the cases that only called them
- [x] `claude-remote`, the parked `_msgvault-sync` and the comments that mention it removed
- [x] `registry/users/{cslab,cslab_karkinos,all}` removed
- [x] The `features.flake` option removed (its CLI template goes in phase 6, see *Notes*)
- [x] `scripts/anywhere.py` and `docs/index.md` removed
- [x] `templates/` and `modules/templates.nix` removed, with the site's generator on `gh-pages`
- [x] Finished specs in `docs/history/`, the cloud plan's IAM and image-bake sections folded into the tutorial, code comments repointed
- [x] `tailscale` changes nothing on darwin when it is imported and not enabled (F10)

## Notes
- Departures from the plan:
  - The two `.keep` files stay: they are what keeps `agent-harness/agents` and `commands` in git,
    and those directories are the defaults of `agentsDir` and `commandsDir`, linked into every home.
  - `cli/` is not touched before phase 6. Every home of Ank's installs the CLI, built from the whole
    of `cli/`, so an edit to a template or to `schema.json` changes the machines, which phases 1 to 5
    may not. Until phase 6 `neusis add feature --type flake` therefore
    writes a file the schema now refuses. Left for phase 6: the `flake` kind of `neusis add feature`, the snapshot of the option
    descriptions, and the comment in `internal/cloud/cloud.go` that names the moved spec.
- F10's cause was the one the plan supposed: the `/etc/resolver/ts.net` entry existed whether or
  not the module was enabled. With the condition on the entry, the darwin fixture with the module
  imported is the bare fixture's derivation.
- Cases: 474 to 470. Gone: `test-mk-dynamic-users-one-module-per-user` (counted an alias's list),
  `test-all-merges-every-lab` (the registry it read is gone) and the 3 of `hm-claude-remote` (the
  module is gone). New: `test-disabled-is-the-bare-darwin-system`.
- `gh-pages` has a commit of its own: the site no longer reads `neusis.templates`, and the porting
  log's page moved. It builds against `main` as it is and against this branch, but `main` without
  `templates/` breaks the site as it was: push `gh-pages` before merging this phase.
