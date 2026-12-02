---
id: EXP-20261201-gn4g57
type: experiment
schema_version: 1
title: Does libfprint master (goodixmoc) enroll and verify a finger on curiosity's Goodix 27c6:6090, and does Windows Hello keep working afterwards?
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
curiosity has a Goodix fingerprint sensor, USB `27c6:6090`, a match-on-chip part (prints are
stored and matched on the sensor). nixpkgs' libfprint 1.94.10 does not list it; upstream
master lists it in the open goodixmoc driver (libfprint work item 783). Does master enroll and
verify a finger on this sensor under the N1X kernel, and does Windows Hello still work after a
print was enrolled from Linux? If so, curiosity gets fprintd with libfprint master for GDM,
the lock screen and sudo (not for the disk: the TPM PIN is asked in the initrd).

## Hypothesis and predictions
H1: goodixmoc at master opens the sensor and enrolls and verifies a finger. If true, `enroll`
completes all stages, `verify` says MATCH for that finger and NO MATCH for another. If false,
the device does not open, enrollment stalls or fails (an unsupported firmware, a full chip
storage), or verify cannot tell fingers apart.
H2: a Linux enrollment leaves Windows Hello's prints alone. If true, Windows Hello signs in by
fingerprint afterwards. If false, Windows asks to set up the fingerprint again.

## Plan
Runs on the installed system (Ank, 2026-12-01).
1. On curiosity as root, `notes/runs/RUN-20261201-gn4gxj/run.sh`: builds libfprint master
   (`libfprint-master.nix`, examples installed, `clear-storage` left out), lists the prints on
   the chip, enrolls one finger, verifies it (and another finger), lists the chip again.
2. Boot Windows and sign in with the fingerprint.

## Success criteria
- H1: enroll completes, verify matches the enrolled finger and rejects another.
- H2: Windows Hello's fingerprint sign-in still works.
If both hold, add fprintd with libfprint master to curiosity. If H1 holds but H2 fails, decide
whether fingerprint on Linux is worth re-enrolling in Windows each time.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261201-gn4gxj]] libfprint master enrolls and verifies on the 27c6:6090; Windows Hello and the Linux print coexist on the chip (done, 2026-12-02)

## Conclusion
Draft by agent:claude, for Ank to approve. Both hypotheses hold on the installed curiosity
([[RUN-20261201-gn4gxj]]):
- H1: libfprint master (0d4cdd5) drives the Goodix 27c6:6090 through goodixmoc: enroll in
  12 stages, MATCH with the enrolled finger, NO MATCH with another.
- H2: Windows Hello and a Linux print share the sensor. libfprint does not see Windows' prints
  (0 listed while Windows had one), a Linux enrollment left Windows' sign-in working, and the
  Linux print survived a Windows sign-in.
On the way: Windows Hello's failure was a broken Hello container, fixed by
`certutil -DeleteHelloContainer` ([[EXP-20261202-ns5adb]]), not the Linux print.
So: fprintd with libfprint master on curiosity (GDM, lock screen, sudo; not the disk, whose
PIN is asked in the initrd), until nixpkgs' libfprint lists the 27c6:6090. Enroll a finger
Windows does not use, to keep the two apart.
