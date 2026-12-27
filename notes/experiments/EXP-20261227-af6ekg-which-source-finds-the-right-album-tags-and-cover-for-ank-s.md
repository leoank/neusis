---
id: EXP-20261227-af6ekg
type: experiment
schema_version: 1
title: "Which source finds the right album, tags and cover for Ank's Hindi film songs: MusicBrainz by fingerprint, Deezer or iTunes, through beets?"
asks: "Which source finds the right album, tags and cover for Ank's Hindi film songs: MusicBrainz by fingerprint, Deezer or iTunes, through beets?"                # what it asks; with found:, its line in lists
found: null               # what came of it, written when it is concluded
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-27
author: agent:claude-neusis-photos-music
protocols: []
materials: []
tags: []
---

## Question
`neusis music` is to add and refresh tags and covers. beets does that with sources that differ in what they
know, and Hindi film songs are what Ank has. Which source finds them, and is it right without asking?

## Hypothesis and predictions
- beets with MusicBrainz and AcoustID recognises at most 3 of the 5 songs by their sound.
- Deezer or iTunes, asked with title and album, find at least 4 of 5, with a cover of 600 px or more.
- At beets' default threshold at least one song is matched to a wrong album (a compilation), so matches have
  to be shown before they are written.

## Plan
Copies of the five FLAC files. Each source alone, `beet import` as single songs, quiet, with the log of
what it would take; then iTunes' search for the covers. What is right is judged by the film in the tags
the files have.

## Success criteria
One source, or two in order, with at least 4 of 5 right and a cover for them.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
