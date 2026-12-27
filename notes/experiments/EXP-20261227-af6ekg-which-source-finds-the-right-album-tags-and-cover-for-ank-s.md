---
id: EXP-20261227-af6ekg
type: experiment
schema_version: 1
title: "Which source finds the right album, tags and cover for Ank's Hindi film songs: MusicBrainz by fingerprint, Deezer or iTunes, through beets?"
asks: "Which source finds the right album, tags and cover for Ank's Hindi film songs: MusicBrainz by fingerprint, Deezer or iTunes, through beets?"                # what it asks; with found:, its line in lists
found: "Deezer by ISRC for who performs, 89 of 89, and iTunes in India for the album, 73, or either, 87; a catalogue's album is not to be taken blindly"
project: PRJ-0001
status: concluded
outcome: positive
review: pending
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

Second plan, before the run ([[RUN-20261227-pmb637]]): all 89 songs of the player's card have an ISRC. Prediction: Deezer knows at least 80 of them by it, all with the right length; MusicBrainz at most 30; iTunes' search by title and album has at least 80 with the same title and length. If Deezer's answer is exact it comes first, since nothing is guessed.

## Success criteria
One source, or two in order, with at least 4 of 5 right and a cover for them.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Two sources, in order. The songs carry an ISRC, and by it Deezer has the right recording for all 89, with its
performers ([[RUN-20261227-pmb637]]). Its album is another than the file's for 20, nearly always a later compilation,
so its album and cover cannot be taken as they are. iTunes in India, asked with title and album, has the file's
own album for 73, with a cover of up to 1500 pixels or more and a genre; one of the two has it for 87.

beets is not needed: with MusicBrainz it took none of five songs by itself, with Deezer three
([[RUN-20261227-af7nkg]]), and MusicBrainz is slow to answer. A fingerprint knew all five and would serve songs
without an ISRC, of which there are none now.

So `neusis music tag` asks Deezer by ISRC for the performers and iTunes for album, genre and cover, compares
lengths, and keeps the file's album unless a catalogue has the recording on one of an earlier year.
