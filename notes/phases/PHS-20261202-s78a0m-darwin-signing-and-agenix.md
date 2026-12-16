---
id: PHS-20261202-s78a0m
type: phase
schema_version: 1
title: Darwin signing and agenix
project: PRJ-0001
status: active
since: null               # the commit it started at: yajna phase start
until: null               # the commit it finished at: yajna phase done
created: 2026-12-02
author: agent:claude
tags: []
---

## Goal
macOS keeps its privacy grants across rebuilds (binaries signed with agenix-held keys, ADR-0022), and agenix's darwin job is robust.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] stable signing 1, darwin binaries signed at activation with `rcodesign` from agenix-held self-signed keys (root-only key for kanata, a home key for saarthi's node and kitty), so macOS keeps their grants across rebuilds; an ADR first ([[EXP-20261123-gmpz81]] showed the requirement stays the same) (ADR-0022 accepted, rogue runs the signed kanata, 2026-11-23)
- [ ] stable signing 2, a kanata rebuild on rogue keeps Input Monitoring without touching System Settings
- [ ] stable signing 3, saarthi's node on rogue runs a copy signed as dev.leoank.saarthi with ank's home key, and a saarthi update keeps its Local Network grant ([[EXP-20261207-spatnj]])
- [ ] one signing job per scope with a registry of programs (ADR-0033, proposed): kanata, comin, saarthi's node and deskflow-core moved onto `neusis.signing.programs`, sandhi signed as dev.leoank.sandhi for Local Network; built and tested, waiting for ank's review and the switch of rogue
- [ ] sandhi keeps its Local Network grant across a sandhi update, after one grant to the first signed copy
- [ ] app bundles on the registry: kitty.app signed with rcodesign keeps Developer Tools and App Management across rebuilds (an experiment first; Developer Tools was missing on 2026-12-16 and Gatekeeper scanned every new binary from its shells)
- [ ] agenix on darwin, the job runs once per load and recovers from a killed run (`keepalive.nix` + `wrapper.nix` from [[EXP-20261124-g1ym5w]] as a neusis module), checked by a switch of rogue

## Notes
Migrated from PRJ-0001's Progress by `yajna phase migrate`.
