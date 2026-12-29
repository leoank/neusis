---
id: AGS-20261229-1d6ev3
type: agent_session
schema_version: 1
title: "Brave configured from Nix: clean toolbar and new tab, tabs on the right, the theme, sync"
model: claude-opus-5-6
harness: claude-code
session_id: 4c00869e-fc4b-49ef-967f-c2a41b4f65ba
host: rogue
started: 2026-12-29T01:17+00:00
active: 2026-12-29T01:47+00:00
finished: 2026-12-29T01:48+00:00
created_entities: [EXP-20261229-1d6eyb, RUN-20261229-1d7039]
edited_entities: []
outcome: done
created: 2026-12-29
author: agent:claude
---

## Task

Ank asked for Brave to be configured properly on all of their machines: none of Brave's icons, a
black new tab with a 24-hour clock alone, tabs on the right, rogue's theme, and sync.

## What happened

[[EXP-20261229-1d6eyb]] came first, on curiosity. `neusis.brave` then got `settings`: merged by
Brave's wrapper on Linux, by a launchd job on Darwin. rebelfleet declares the look, sync of every
type, and the extensions of curiosity as a policy: on curiosity first, rogue later (Ank).

Ank decided: the Shields lion stays in the address bar, and sync has everything. Decided without
asking: a130's Brave is left as it is, since macOS 27 lets no other program write its data.
