# ADR-0047: One option namespace per capability, `neusis.<capability>`

Status: accepted (ank, 2026-12-23)
Date: 2026-12-23

## Context
Option names follow no rule: `neusis.service.secrets` in a home and
`neusis.services.secrets` on a system, `neusis.services.mail-sync` beside
`neusis.home-update` and `neusis.mpd`, all of which run a service (plan §3.3, F9).

Keeping a `services.` level was considered. Every attempt at a rule for what belongs under it
needed judgement.

## Decision
- A capability has one directory, one option namespace `neusis.<capability>` and one export
  name, all the same word. Its system and home parts share the namespace.
- `neusis.services.*` and `neusis.service.*` go, without aliases (ADR-0038).
- A test compares each export's declared options with its name.

## Consequences
- Every machine file and bundle that sets an option changes once.
- `neusis.host`, `neusis.lab` and `neusis.access` are taken by the core.
