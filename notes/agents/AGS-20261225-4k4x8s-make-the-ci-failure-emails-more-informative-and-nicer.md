---
id: AGS-20261225-4k4x8s
type: agent_session
schema_version: 1
title: make the CI failure emails more informative and nicer
model: claude-opus-5-6
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-25T04:11+00:00
active: 2026-12-25T05:01+00:00
finished: 2026-12-25T05:01+00:00
created_entities: ["[[REV-20261225-4t867q]]"]
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-25
author: agent:claude-neusis-ci-mail
---

## Task

Make the emails about failed CI runs say what failed, why, and what it means for the machines, in
neusis and in rebelfleet, without a new service, and without changing what the public issues hold or
when a second email goes out. On branches; Ank pushes and merges.

## What happened

- `neusis-ci-mail`, a package of its own beside `neusis-notify`, writes the email in HTML and text;
  `alert.sh` calls it and falls back to the plain sentence. Python, for the escaping and the reading of
  logs; a host never gets it.
- The reading of logs was tried on the logs of 16 failed jobs of both repositories, among them the two
  of issue #106: a package check whose log names no error, and a download that codeberg.org answered
  with 504.
- The log of a job that still runs cannot be fetched, so `promote.yml` keeps the output of its step
  for the email about a promotion that failed itself.
- Decided without asking: a held group still mails only once, when its issue opens, as before; the
  subject starts with the repository in brackets instead of "auto-update:".
- [[REV-20261225-4t867q]] was pre-reviewed. Its seven threads were fair: the first verdicts of a
  network fault were too easily given.
- rebelfleet's half is its branch `ci-mail`, its `alert.sh` run through the same check.
