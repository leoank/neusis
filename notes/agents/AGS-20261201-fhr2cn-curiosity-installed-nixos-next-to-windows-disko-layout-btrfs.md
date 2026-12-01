---
id: AGS-20261201-fhr2cn
type: agent_session
schema_version: 1
title: "curiosity installed NixOS next to Windows: disko layout, btrfs on LUKS2 (TPM2 + passphrase), zram, and the live ISO kept as curiosity-live"
model: "claude-opus-5-5"
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-01T14:09+00:00
finished: null
created_entities: [EXP-20261201-fsf3ac, RUN-20261201-fsmbej, EXP-20261201-gn4g57, RUN-20261201-gn4gxj]
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-01
author: agent:claude
---

## Task
Ank asked for curiosity's config as an installed NixOS next to Windows, following anvesana's
DOC-20261122-327b2e, with the disk layout in disko (as the source of truth, not necessarily to
partition with), facts from curiosity over SSH and anvesana's latest agent sessions, and an
opinion on nixos-facter.

## What happened
- Read the plan and anvesana's 2026-11-30 sessions; on curiosity read the partitions (GUIDs,
  names, types, attributes, sectors), TPM 2.0, Secure Boot off, and that the N1X kernel has
  no CONFIG_HIBERNATION. `wimcapture` of C: was running; left it alone.
- Ank chose btrfs subvolumes, LUKS2 with TPM2 + passphrase, zram with an empty `@swap`
  subvolume for later hibernation, and keeping the live ISO. No nixos-facter: anvesana's n1x
  module covers the hardware by hand.
- Wrote `machines/_curiosity/disko.nix` (Windows partitions declared as on disk, so disko's
  create step leaves them; numbering checked against sgdisk's fallback), and
  `_curiosity/live.nix`; `curiosity.nix` is now the installed system, `curiosity-live` its
  `extendModules` with the live layer (comin off there, or it would switch the stick to the
  installed layout).
- Surprise: systemd-boot asserts `kernel.features.efiBootStub`, which anvesana's
  `linuxManualConfig` kernel did not declare although its config has CONFIG_EFI_STUB=y. Fixed
  in anvesana's nix/kernel.nix (passthru only; kernel drvPath unchanged), uncommitted there.
- Secure Boot off means PCR 7 alone does not protect the TPM-sealed key: recommended a PIN
  (`--tpm2-with-pin`). Planned [[EXP-20261201-fsf3ac]] with [[RUN-20261201-fsmbej]] to check
  the TPM unlock and PCR 7's stability before the install.
- ADR-0024 (proposed), docs/curiosity-install.md, tests. T0 368/368 on both sets with
  anvesana overridden to the local fix.
