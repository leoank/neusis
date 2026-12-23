# ADR-0045: A lab's wiring is option defaults read from `neusis.lab` and `neusis.host`; features go

Status: accepted (ank, 2026-12-23)
Date: 2026-12-23
Supersedes: features in ADR-0005

## Context
Features kept opinions and secret paths out of reusable modules, but `features/` came to
hold three things: generic presets, Ank's wiring with lab names written in, and flake-parts
modules that are not features at all (plan §3.3, F2). Most of the wiring is a lab's data
written as code, usable by no other lab.

## Decision
- The builders set two read-only options on every system and home: `neusis.host` (the
  machine's entry) and `neusis.lab` (the lab's, with builders and access resolved). Both are
  null where no builder is involved, so a module still evaluates alone.
- A module's option defaults may read them, in the module's own file (the table in plan
  §4.4). No library module reads a lab by name.
- A generic preset becomes a module with an `enable`. Wiring that connects the fleet's own
  services becomes a fleet module, listed in `flake.neusis.modules`.
- `flake.neusis.features` is removed.

## Consequences
- A machine in a lab writes `neusis.tailscale.enable = true` and has the lab's tailnets.
- A default that depends on the lab is visible in one place, the option's declaration.
