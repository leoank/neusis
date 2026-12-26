---
id: REV-20261226-6m9h6b
type: review
schema_version: 1
title: "Deskflow: the fix for the deadlock on closing a TLS connection"
project: PRJ-0001
target:
  kind: branch               # branch | range | page | run | experiment | phase
  ref: neusis/deskflow-deadlock
base: 9201c1a119fcdab967bc1eff155beae03a8d02ba
head: 577c3af591968e6ebfdfae1e4c766821a07a2261
rounds: [9201c1a119fcdab967bc1eff155beae03a8d02ba]
paths: []
about: []             # the pages it is about: experiments, runs, a project
status: open              # open | changes_requested | approved | merged | closed
created: 2026-12-26
author: agent:claude
---

## Summary

deskflow 1.27.0 can deadlock on closing a TLS connection, and a server that had handed its input to the
machine that dropped off then swallows every click and key. The module's default package carries
upstream's fix (deskflow#10210) until a release has it. [[AGS-20261226-6m9hry]]

## Threads
