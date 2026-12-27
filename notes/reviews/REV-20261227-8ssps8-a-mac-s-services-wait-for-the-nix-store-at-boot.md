---
id: REV-20261227-8ssps8
type: review
schema_version: 1
title: A Mac's services wait for the Nix store at boot
project: PRJ-0001
target:
  kind: branch               # branch | range | page | run | experiment | phase
  ref: neusis/boot-services
base: 0611c9004544087c01c082df9c0e5752a7094778
head: 14c6f45b119580aa042fa9c350bc8116c4d93272
paths: []
about: []             # the pages it is about: experiments, runs, a project
status: approved          # open | changes_requested | approved | merged | closed
created: 2026-12-27
author: agent:claude-neusis-boot-services
---

## Summary

At a Mac's boot launchd starts daemons before `/nix` is mounted; a job whose program is in the store ends
with `EX_CONFIG` and stays down. eternal-terminal, anvesana's monitor and the tailscale bring-up run
`/bin/wait4path /nix/store` first now, as nix-darwin's own jobs do. sandhi's helper is the same fix on
rebelfleet's `rebelfleet/boot-services`. Not tried at a real boot. [[AGS-20261227-8gj5ay]]
- 2026-12-27 08:47 ank approved at 14c6f45

## Threads
