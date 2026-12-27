---
id: AGS-20261227-4s69ts
type: agent_session
schema_version: 1
title: "neusis smb on NixOS too: mount, umount and status for the shares curiosity automounts"
model: claude-opus-5-6
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-27T04:21+00:00
active: 2026-12-27T05:06+00:00
finished: 2026-12-27T05:10+00:00
created_entities: ["[[REV-20261227-5keehp]]"]
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-27
author: agent:claude-neusis-smb-linux
---

## Task

Ank: the SMB tools on curiosity should be under the `neusis` command as they are on rogue; "keep things
consistent across the fleet and remove duplicate features".

## What happened

- The module gave `neusis smb` to Macs alone. NixOS has it now, on the systemd automount that was there:
  `mount` opens the directory and prints systemd's reason when that fails, `umount` stops the mount unit,
  `status` asks systemd, so it does not mount the share by looking.
- Unmounting needs an administrator (polkit asks). It refuses while a program has a file open. A unit that
  requires the mount, or has its directory in it, is stopped first instead: that is systemd's rule.
- `vm-smb-mount` runs it against a Samba server. With the server gone, `mount` says so after 45 seconds and
  `umount` works, after about 90 more.
- A test VM drops a module's `fileSystems`; the test gives them back through `virtualisation.fileSystems`.
- The fleet's shares become one list for rogue and curiosity, in rebelfleet.
- Not tried on curiosity itself, which was asleep.
