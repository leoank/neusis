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
active: 2026-12-27T21:38+00:00
finished: 2026-12-27T21:51+00:00
created_entities: ["[[EXP-20261227-9yt04c]]", "[[RUN-20261227-9z4dvw]]", "[[EXP-20261227-af6ekg]]", "[[RUN-20261227-af7nkg]]", "[[RUN-20261227-nzngkf]]", "[[RUN-20261227-pmb637]]"]
edited_entities: []
outcome: done          # done | failed | aborted | pending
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
- The first real backup: ten events, 10 624 pictures and videos, all in Drive. `check` had found 506 misplaced
  files before it, which Ank had put right.
- `neusis music` has `status`, `import`, `export`, `tag` and `organize`. Ank uses one card in the camera and the
  player: its 89 songs were imported, retagged and named by album, the sound the same by ffmpeg. Not yet seen:
  `export` to the real card, which Ank formats first, and the covers on the player.
- `status` calls a card safe to format without a word on hidden folders it may not read. On Ank's card some
  5 GB were in one, probably its Trash.
- Open: albums in Google Photos, which would need uploads and a login of their own.
