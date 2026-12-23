---
id: PHS-20261223-0gtxa8
type: phase
schema_version: 1
title: "Cleanup 1: dead weight"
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
Nothing unused is left in the tree, and nothing changes. `docs/cleanup-plan.md` §5, phase 1.
Check: `fleet-diff` equal, T0, T1; the nix-unit count (474 at the start) falls only with a reason per case.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [ ] `lib/utils.nix` and the user-builder aliases removed, with the cases that only called them
- [ ] `claude-remote`, the parked `_msgvault-sync` and the comments that mention it removed
- [ ] `registry/users/{cslab,cslab_karkinos,all}` removed
- [ ] The `features.flake` option and its CLI template removed
- [ ] `scripts/anywhere.py` and `docs/index.md` removed
- [ ] `templates/` and `modules/templates.nix` removed, with the site's generator on `gh-pages`
- [ ] Finished specs in `docs/history/`, the cloud plan's IAM and image-bake sections folded into the tutorial, code comments repointed
- [ ] `tailscale` changes nothing on darwin when it is imported and not enabled (F10)

## Notes
