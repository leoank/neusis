---
id: PHS-20261202-s78bb9
type: phase
schema_version: 1
title: curiosity
project: PRJ-0001
status: done
since: null               # the commit it started at: yajna phase start
until: null               # the commit it finished at: yajna phase done
created: 2026-12-02
author: agent:claude
tags: []
---

## Goal
curiosity (N1X laptop) as a full NixOS machine next to Windows: installed, encrypted with a TPM unlock, fingerprint sign-in, shared input with rogue (ADR-0020, ADR-0023, ADR-0024).

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] a GNOME live disk on a USB stick whose host key and sandhi identity come from SPARKDATA (ADR-0020, ADR-0023)
- [x] installed next to Windows, btrfs on LUKS2, systemd-boot on the shared ESP, curiosity-live kept (ADR-0024, 2026-12-02)
- [x] the root unlocked by the TPM with a PIN on PCR 7 ([[EXP-20261201-fsf3ac]], 2026-12-02)
- [x] fingerprint sign-in at GDM, the lock screen and sudo through fprintd on libfprint master ([[EXP-20261201-gn4g57]], 2026-12-02)
- [x] deskflow with rogue as the server, layouts switched at runtime, clipboard on Wayland (2026-12-02)

## Notes
Migrated from PRJ-0001's Progress by `yajna phase migrate`.
