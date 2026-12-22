---
id: RUN-20261201-fsmbej
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261201-fsf3ac
protocols: []
status: done           # planned | in_progress | done | aborted
created: 2026-12-01
author: agent:claude
script: notes/runs/RUN-20261201-fsmbej/run.sh
commit: unknown
asks: TPM2 slots on PCR 7 enroll and unlock loop-file LUKS2 volumes, with and without a PIN, a wrong PIN is refused
found: PCR 7 the same in four readings across a Windows boot and a reboot (done, 2026-12-02)
---

## Notes
Planned, not run yet: deferred to the installed system (Ank, 2026-12-01), before step 6 of
docs/curiosity-install.md; it needs root, so Ank runs it. Copy the script to
curiosity (it has no neusis checkout), then `run.sh enroll` once, `run.sh pcrs` after a Windows
boot and again after a plain reboot. The readings and logs go to SPARKDATA under
`runs/RUN-20261201-fsmbej/`. Not under the script's control: the firmware's TPM state and
whatever Windows measures or changes between the readings.

Step 1, 2026-12-02 18:31-18:4x UTC, installed curiosity (BIOS G2621NMS.111, Secure Boot
off, TPM IFX1523 on tpm_crb), as root, readings in /var/lib/neusis-runs/RUN-20261201-fsmbej/:
- A first attempt failed before any enrollment: the test passphrase was base64 with a
  trailing newline, which `--key-file` keeps and `$PASSWORD` drops. Fixed in the script.
- Enroll on PCR 7, without and with a PIN: both ok (key slot 1). systemd-cryptenroll did not
  take `$NEWPIN` here and asked for the PIN on the terminal; Ank typed the script's 4826.
- Unlock the PIN-less volume as the initrd does (`systemd-cryptsetup attach … tpm2-device=auto,
  headless`): ok. Unlock with the right PIN: ok.
- Wrong PIN 0000: the TPM refused it (`Bad PIN`, TPM_RC 0x98e, authorization failure), and
  then the volume unlocked anyway with no input. Most likely systemd's password agent had
  cached the PIN typed at the first prompt in the kernel keyring and retried with it; not
  verified. So the script's `wrong_pin: unlocked` is that retry, not the TPM accepting 0000.
  The check needs the keyring cleared, or its own boot, to be clean.
- PCR 7 (sha256) 25e66d123d4744f9051e04a5fbc0cec73152dc0e33d5da23524360830618721f in both
  readings of this boot.

Step 2, 2026-12-02 19:26 UTC, NixOS again after booting Windows from systemd-boot (BitLocker
resumed there with `manage-bde -protectors -enable C:`; Windows' `Get-Tpm`: ready, not locked
out, LockoutCount 1 from the wrong-PIN check): PCR 7 the same, 25e66d12…; PCRs 0-4 and 6 the
same as step 1; PCR 5 (boot-loader-config) changed.

Step 3, 2026-12-02 19:34 UTC, after a plain reboot into NixOS: PCR 7 the same, 25e66d12…;
PCR 5 changed again (it varies between boots; nothing here binds to it).

The script ran from copies on curiosity, edited during the run (the readings' directory on the
installed disk, the passphrase's newline) and committed with this page afterwards, hence
`commit: unknown`; the committed script is what ran in steps 1-3.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [x] `run.sh enroll` on the installed curiosity (2026-12-02)
- [x] Windows boot, then `run.sh pcrs` (PCR 7 unchanged)
- [x] plain reboot, then `run.sh pcrs` (PCR 7 unchanged)
