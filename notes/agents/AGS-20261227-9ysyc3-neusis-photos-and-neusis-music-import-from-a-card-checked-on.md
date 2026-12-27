---
id: AGS-20261227-9ysyc3
type: agent_session
schema_version: 1
title: "neusis photos and neusis music: import from a card, checked, one way, with a second copy that decides when a card is safe to format"
model: claude-opus-5-6
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-27T09:04+00:00
active: 2026-12-27T20:58+00:00
finished: null
created_entities: ["[[EXP-20261227-9yt04c]]", "[[RUN-20261227-9z4dvw]]", "[[EXP-20261227-af6ekg]]", "[[RUN-20261227-af7nkg]]", "[[RUN-20261227-nzngkf]]", "[[RUN-20261227-pmb637]]"]
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-27
author: agent:claude-neusis-photos-music
---

## Task

Ank: under `neusis`, a tool that brings photos from an SD card to the Mac, and one for the card of a music
player. Decided with Ank: one way, the layout of ADR-0055, and Google Drive for the second copy.

## What happened

- `neusis photos` is there: `status`, `import`, `backup`. Tried on an exFAT disk image with some of Ank's
  pictures and a clip, into a library of its own; not on a real card.
- Of Ank's events only the Japan trip was in Drive. The seven others (45 GB) and the videos in `Movies`
  (87 GB) were not.
- Ank's clips in `Movies` were moved into their events, with a link at each old place for Resolve's projects
  and a log to undo it (`~/.local/state/neusis/move-movies.jsonl`). Two were in an event already.
- To do: `neusis music`, once the player's card has been seen; the module enabled in rebelfleet; the first
  real backup, with step 4 of [[EXP-20261227-9yt04c]].
