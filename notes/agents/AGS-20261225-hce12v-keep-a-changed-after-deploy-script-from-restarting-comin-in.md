---
id: AGS-20261225-hce12v
type: agent_session
schema_version: 1
title: Keep a changed after-deploy script from restarting comin in the middle of a Mac's update
model: claude-opus-5-6
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-25T15:49+00:00
active: 2026-12-25T16:05+00:00
finished: 2026-12-25T16:05+00:00
created_entities: ["[[REV-20261225-hnyfv2]]"]
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-25
author: agent:claude-neusis-comin-hook
---

## Task

Ank: "look at why the comin deploy failed on rogue", then the fix on a branch with a test. Ank pushes
and merges.

## What happened

- rogue had switched to rebelfleet c135345, and comin had marked that deploy failed: "comin stopped
  before the deployment finished". comin's settings held the store path of the script it runs after a
  deploy, the CI email change had made another script of it, so its plist changed and launchd restarted
  comin in the middle. The switch went on without it (outlive-comin.sh); the script never ran, so the
  update log lacks the deploy, and a switch that really broke after the restart would send no email.
- comin is now given `/etc/neusis/auto-update-hook`. Not a command on PATH, which `neusis --help` would
  list. The test compares comin's service under two hooks; with the store path it failed.
- What still restarts comin in the middle of a deploy on a Mac, and marks it failed: comin's own
  update, and its other settings (signers, branch, url). The deploy that brings this change is one.
