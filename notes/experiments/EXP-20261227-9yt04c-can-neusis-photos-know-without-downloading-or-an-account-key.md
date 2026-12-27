---
id: EXP-20261227-9yt04c
type: experiment
schema_version: 1
title: Can neusis photos know, without downloading or an account key, that a file in the Google Drive app's folder is uploaded, for thousands of files?
asks: Can neusis photos know, without downloading or an account key, that a file in the Google Drive app's folder is uploaded, for thousands of files?                # what it asks; with found:, its line in lists
found: "yes: macOS says it per file, 7337 files in 15.6 s, nothing downloaded, and never before Google has the file"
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
`neusis photos` says a card is safe to format when every file on it has a second copy. Ank's second copy
is a folder of the Google Drive app, which macOS shows as a File Provider: a file there may be only on the
Mac still, waiting. Can a program tell the two apart without downloading the file, and without a Google
login of its own, quickly enough for some 7 000 files?

## Hypothesis and predictions
H1: macOS keeps the state per file (`NSURLUbiquitousItemIsUploadedKey`), and answers from its own database.
- Every file of the Japan trip, which has been in Drive for months, is said to be uploaded.
- Asking does not download: a file without data on the disk (0 blocks) has none after.
- One process that asks for all of them, with the system's own JavaScript, takes under 30 s.
- `fileproviderctl evaluate`, a process a file, takes more than 20 ms each, so minutes for all.

If H1 is false the state is missing, wrong for old files, or costs a download or a request to Google each,
and the copy has to be made and checked by rclone with a login of its own.

## Plan
1. List the files of `My Drive/photography`, with their size and blocks.
2. Ask by both ways: 50 files with `fileproviderctl`, all of them with JavaScript.
3. Compare the blocks after.
4. A file just written, before and after its upload. This writes to Ank's Drive, so it is done with the
   first real backup.

## Success criteria
All old files uploaded, no block more on the disk, all of them asked in under 30 s; and in step 4 a file
is not said to be uploaded before it is.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Yes. `NSURLUbiquitousItemIsUploadedKey` tells an uploaded file from a waiting one, without a download and
without a Google login. All 7337 files of a backup months old were said to be uploaded, in 15.6 s and with no
block more on the disk ([[RUN-20261227-9z4dvw]]). Files just copied were said to be waiting, then uploaded, and
in a sample of 2690 taken during the upload the ones said to be uploaded were exactly the ones with an ID from
Google ([[RUN-20261227-nzngkf]]).

So `neusis photos status` counts a file in Drive's folder as backed up only when macOS says it is uploaded,
and needs neither rclone nor a login. This was seen with the Google Drive app on one Mac; another cloud's app
should answer the same key but was not tried.
