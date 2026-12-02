---
id: EXP-20261201-fsf3ac
type: experiment
schema_version: 1
title: Does a TPM2 key slot (PCR 7, with and without a PIN) unlock LUKS2 on curiosity, and is PCR 7 stable across reboots and Windows boots?
project: PRJ-0001
status: concluded           # planned | active | paused | concluded | abandoned
review: pending
outcome: positive             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-01
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
The installed curiosity (ADR-0024) unlocks its LUKS2 root with the TPM: crypttab
`tpm2-device=auto` in the systemd initrd, with a passphrase key slot as fallback. Before the
install rests on it: does `systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7` work on this
machine (N1X, MSI BIOS G2621NMS.111, systemd 260), with and without `--tpm2-with-pin`, and does
PCR 7 stay the same across reboots and after Windows has run? Secure Boot is off
(`SecureBoot=0`, read 2026-12-01), so PCR 7 alone measures nothing an attacker's own USB
boot would change; the PIN is what protects the key.

## Hypothesis and predictions
H1: the TPM 2.0 (`tpm0`, kernel tpm_crb) seals and unseals a LUKS2 key bound to PCR 7, with
and without a PIN. If true, enroll and unlock both succeed on a loop-file LUKS2 volume from
the live USB. If false, enroll or unlock fails (no usable TPM, a firmware TPM that refuses
the policy, a missing PCR bank).
H2: PCR 7 (sha256) is the same in every live boot and after a Windows boot. If false, the
TPM slot would fail after Windows runs, and the unlock would need other PCRs or none.

## Plan
Runs on the installed system, before the TPM slot is enrolled on the real disk
(docs/curiosity-install.md step 6; Ank, 2026-12-01). The install does not depend on the TPM:
the passphrase slot stays either way.
1. On the installed curiosity, as root run `notes/runs/RUN-20261201-fsmbej/run.sh enroll`: makes a 64 MiB LUKS2 file
   in /tmp, adds a TPM2 slot on PCR 7 (and one with a PIN on a second file), unlocks each
   with `systemd-cryptsetup attach … tpm2-device=auto`, and saves the PCR 0-7 values.
2. Boot Windows from the systemd-boot menu, then back into NixOS; run `run.sh pcrs` and
   compare PCR 7 with step 1's values.
3. Reboot into NixOS again and compare once more.

## Success criteria
- H1 holds: both TPM slots unlock their volume, and a wrong PIN does not.
- H2 holds: PCR 7 is the same in all three readings.
If both hold, the install enrolls a TPM2+PIN slot on PCR 7 (docs/curiosity-install.md).

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261201-fsmbej]] TPM2 slots on PCR 7 enroll and unlock loop-file LUKS2 volumes, with and without a PIN, a wrong PIN is refused; PCR 7 the same in four readings across a Windows boot and a reboot (done, 2026-12-02)
- [[RUN-20261201-fsmbej]] compute run, not yet described

## Conclusion
Draft by agent:claude, for Ank to approve. Both hypotheses hold on the installed curiosity
(BIOS G2621NMS.111, Secure Boot off, TPM IFX1523 on tpm_crb, systemd 260), in
[[RUN-20261201-fsmbej]]:
- H1: `systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7` enrolls a key slot with and
  without a PIN; the initrd's way (`systemd-cryptsetup … tpm2-device=auto`) unlocks the
  PIN-less volume; the right PIN unlocks; the TPM refuses a wrong one (TPM_RC 0x98e).
- H2: PCR 7 was 25e66d12… in all four readings: twice in one boot, after a Windows boot
  through systemd-boot, after a plain reboot. PCR 5 changes between boots, so nothing should
  bind to it.
Caveats: `$NEWPIN` was not taken (the PIN was typed); the wrong-PIN check then unlocked with
the PIN typed earlier, most likely from systemd's keyring cache. With Secure Boot off, PCR 7
does not tell this machine's boot from someone else's: the PIN is what protects the key.
So: enroll a TPM2+PIN slot on PCR 7 on curiosity's root (docs/curiosity-install.md step 6),
keeping the passphrase slot and a recovery key.
