---
id: RUN-20261227-nzngkf
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261227-9yt04c
asks: "files just copied into Drive's folder, during and after their upload: does what macOS says agree with the ID Google gives a file it has?"                # what was tried; with found:, its line in lists
found: "2690 files: the 105 said to be uploaded have an ID from Google, the 2585 said to be waiting have none; 44 files (708 MB) went from waiting to uploaded within a minute"               # what it showed
protocols: []
status: done           # planned | in_progress | done | aborted
created: 2026-12-27
author: agent:claude-neusis-photos-music
script: notes/runs/RUN-20261227-nzngkf/idcheck.sh           # executable that re-creates this run, relative to the repo root
commit: 581dfecbc1cc97b916885dcff73ddd76ca5a1505
host: rogue
---

## Notes
Step 4 of the plan, with Ank's first real backup. Event 7 (44 files) was copied first: `neusis photos status`
counted all 44 as uploading for the first 22 s and as backed up 45 s after the copy. All 44 are the same byte
for byte as the originals. The other events were then copied and asked about while they waited: `idcheck.log`.

The ID is in the extended attribute `com.google.drivefs.item-id#S`, which the app writes. A waiting file has
no such attribute, so it is a second sign, not macOS's own, that Google has the file.

## Reproduce
Run `script` from the repo root with the events' folders in Drive; it only reads. It needs macOS with the
Google Drive app, and its counts are those of the moment: to see waiting files, copy some in first.

## Checklist
- [x] a file just copied is waiting, then uploaded
- [x] no file is said to be uploaded without an ID from Google
