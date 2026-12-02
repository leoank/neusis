---
id: PHS-20261202-s789hz
type: phase
schema_version: 1
title: kalam-zero
project: PRJ-0001
status: done
since: c7b40faaec6f95ae93d947a90b4be0c5c9f0e7d0
until: null               # the commit it finished at: yajna phase done
created: 2026-12-02
author: agent:claude
tags: []
---

## Goal
A portable kalam that needs nothing but Neovim: plugin-free fallbacks for the shortcuts, tested on Neovim 0.8-0.11, released as `kalam-zero` (ADR-0016, ADR-0018).

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] 1. `_flavors/zero`, `packages.kalam-zero` and the portable `kalam-zero-init`, checked for store paths and loaded headless (ADR-0016) (since c7b40fa)
- [x] 2. built-in fallbacks for the plugin shortcuts (pickers, grep, netrw, sessions, diagnostics, LSP, OSC 52, statusline), each exercised headless (since c7b40fa)
- [x] 3. CI runs the headless test on Neovim 0.8, 0.9, 0.10 and 0.11 release builds ([[EXP-20261103-g9kpxs]]) (since a47b91b)
- [x] 4. inline mini's editing set, mini.pick and mini.clue into init.lua, active on 0.10+ (ADR-0018, replaces the bundle) (since 84ac318)
- [x] 5. the rolling `kalam-zero` GitHub release and `docs/kalam/zero.md` (since f5e33ee)

## Notes
Migrated from PRJ-0001's Progress by `yajna phase migrate`.
