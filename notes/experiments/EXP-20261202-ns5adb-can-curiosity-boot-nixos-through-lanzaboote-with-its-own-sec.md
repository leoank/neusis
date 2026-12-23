---
id: EXP-20261202-ns5adb
type: experiment
schema_version: 1
title: Can curiosity boot NixOS through lanzaboote with its own Secure Boot keys next to Microsoft's, and does Windows Hello work again with Secure Boot on?
project: PRJ-0001
status: concluded           # planned | active | paused | concluded | abandoned
review: approved
approval: {by: ank, on: 2026-12-23}
outcome: negative             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-02
author: agent:claude
protocols: []
materials: []
tags: []
found: Can curiosity boot NixOS through lanzaboote with its own Secure Boot keys next to Microsoft's, and does Windows Hello work again with Secure Boot on?
---

## Question
Secure Boot is off on curiosity (turned off for the NixOS live USB). On this Copilot+ laptop
Windows Hello runs with Enhanced Sign-in Security, which needs virtualization-based security,
which needs Secure Boot: on 2026-12-02 Windows reported the Hello PIN "currently unavailable"
and its fingerprint setup sat on a dead dialog, with the sensor empty, the Goodix driver OK
and the TPM ready. Can Secure Boot come back on with NixOS still booting, by lanzaboote
signing its kernels and initrds with curiosity's own keys, enrolled in the MSI firmware next
to Microsoft's so Windows keeps booting? And does Windows Hello then work?

Checked before: the N1X kernel config does not lock the kernel down under Secure Boot
(LOCK_DOWN_KERNEL_FORCE_NONE, no LOCK_DOWN_IN_EFI_SECURE_BOOT) and does not force module
signatures (MODULE_SIG_FORCE unset), so the unsigned out-of-tree modules (nvidia, spi-hid,
n1x-lps0) should still load.

## Hypothesis and predictions
H0 (cause): Windows shows Secure Boot off and VBS not running, with ESS (SecureBiometrics)
enabled. If not, Secure Boot is not why Hello fails, and this experiment stops here.
H1: MSI BIOS G2621NMS.111 lets the owner put the firmware in setup mode and enroll custom
keys (`sbctl enroll-keys --microsoft`), keeping Microsoft's.
H2: with Secure Boot on, lanzaboote's signed images boot NixOS (TPM2+PIN unlock re-enrolled
after PCR 7 changes) and Windows Boot Manager still boots (BitLocker asks for its recovery
key once).
H3: Windows then reports VBS running, and Hello's PIN and fingerprint enroll.
H4 (side): the fingerprint print Linux enrolls does or does not survive Windows' enrollment,
the open half of [[EXP-20261201-gn4g57]].

## Plan
1. In Windows: `Confirm-SecureBootUEFI`, Win32_DeviceGuard's VBS status and services, the
   SecureBiometrics registry key (H0).
2. In the BIOS: find the Secure Boot mode, key management and setup-mode options; photograph
   them (H1).
3. In neusis, on a branch: lanzaboote for curiosity (systemd-boot replaced, keys in
   /var/lib/sbctl, made with `sbctl create-keys`); build; switch; check `sbctl verify`.
4. Firmware to setup mode; `sbctl enroll-keys --microsoft`; Secure Boot on; boot NixOS
   (passphrase, then re-enroll TPM2+PIN on the new PCR 7); boot Windows (BitLocker recovery
   key once, then `manage-bde -protectors -enable C:`).
5. In Windows: VBS status, Hello PIN, fingerprint enrollment (H3); back in Linux, list the
   sensor's prints (H4).
Rollback at any step: Secure Boot off in the BIOS restores today's state; the passphrase and
the recovery keys open both systems.

## Success criteria
H0-H3 hold. Then an ADR for Secure Boot on curiosity, and the live USB documented as needing
Secure Boot off (or signed later).

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.

## Conclusion
Draft by agent:claude, for Ank to approve. Stopped at H0, which does not hold: Secure Boot off
is not why Windows Hello failed on curiosity (2026-12-02, checks run by Ank in Windows).
- VBS runs without Secure Boot here (status 2, services HVCI and System Guard), against the
  prediction.
- The Hello PIN was "unavailable" because Hello's container was broken: HelloForBusiness
  event 7002 "Failed to load an existing Windows Hello container" (0x80070490), no
  protectors on disk. `certutil -DeleteHelloContainer`, a sign-out and a new PIN fixed it.
- With the PIN back, the fingerprint enrolled and signs in, with Secure Boot still off,
  though Biometrics event 1600 ("failed to start its secure component", 0x80070032) is in the
  log back to its oldest entry (02/08/2026).
So lanzaboote and custom Secure Boot keys are not needed for Windows Hello; nothing was
changed in the firmware. Secure Boot with own keys stays a separate question (it would make
the TPM's PCR 7 tell this machine's boot from an attacker's), not tried here.
