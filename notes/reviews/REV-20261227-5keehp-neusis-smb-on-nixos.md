---
id: REV-20261227-5keehp
type: review
schema_version: 1
title: neusis smb on NixOS
project: PRJ-0001
target:
  kind: branch               # branch | range | page | run | experiment | phase
  ref: neusis/smb-linux
base: d203a56c984b429058bb2729f322b20b325668cb
head: 56d83c01b14f9101de0b734529e44cf20a6a8909
paths: []
about: [PRJ-0001]
status: approved          # open | changes_requested | approved | merged | closed
created: 2026-12-27
author: agent:claude-neusis-smb-linux
---

## Summary

`neusis smb <share> mount|umount|status` was for Macs alone; NixOS has it now, on the systemd automounts
the module already made. One command for both, and `vm-smb-mount` runs it against a Samba server.
[[AGS-20261227-4s69ts]]
- 2026-12-27 08:48 ank approved at 56d83c0

## Threads
