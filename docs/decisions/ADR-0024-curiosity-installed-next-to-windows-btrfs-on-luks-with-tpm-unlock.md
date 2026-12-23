# ADR-0024: curiosity is installed next to Windows: btrfs on LUKS2 unlocked by the TPM, systemd-boot on the shared ESP, and the live disk kept as curiosity-live

Status: accepted (ank, 2026-12-23)
Date: 2026-12-01

## Context
curiosity ran only as a live disk (ADR-0020): a GNOME ISO on a USB stick whose host key and
sandhi identity come from the SPARKDATA drive at each boot, with the store in RAM. anvesana's
plan (DOC-20261122-327b2e) moves it onto the NVMe: archive Windows to the lab share, shrink
C: to about 250 GB, and install NixOS in the ~1.5 TB that frees, between C: and the WinRE and
BIOS_RVY partitions. The plan left the filesystem, encryption and swap to neusis.

What shaped the choices (read on curiosity, 2026-12-01):
- The ESP is MSI's 300 MB one and Windows Boot Manager lives there; too small for NixOS's
  kernels and initrds.
- Since BIOS 111 Linux can write EFI boot entries (`efibootmgr` from the live USB).
- A TPM 2.0 is present; Secure Boot is off.
- The N1X kernel (anvesana: Ubuntu's linux-nvidia 7.0 config) is built without
  `CONFIG_HIBERNATION`; it has `CONFIG_EFI_STUB`, btrfs, dm-crypt and zram.
- The disk holds the host key, which decrypts every agenix secret of the host.

Alternatives considered:
- **ext4 or xfs** instead of btrfs: simpler, but no compression and no snapshots before
  kernel and driver bumps, which on this machine are frequent and untested elsewhere.
- **No encryption**: the host key and everything it decrypts in plaintext on a laptop disk.
- **LUKS with a passphrase only**: safe, but a passphrase at every boot; the TPM with a short
  PIN gives the same protection against someone booting their own OS (Secure Boot is off,
  so PCR 7 alone would not) with less typing, as Windows' TPM+PIN already does here.
- **A swap partition sized for hibernation**: the kernel cannot hibernate, and a partition
  fixes the decision on the disk; a btrfs subvolume can take a swapfile later.
- **nixos-facter or a generated hardware-configuration.nix**: anvesana's `n1x` module
  already sets the kernel, initrd modules and firmware by hand; the generated file would
  add only `nvme`, `usb_storage` and a guessed card reader, and facter's generated modules
  would compete with n1x on a machine hwinfo knows little about.
- **Replacing the live ISO**: it is the recovery path for a machine whose kernel no cache
  holds, and the place to try a build before installing it.

## Decision
- **Disk** (`machines/_curiosity/disko.nix`): Windows' five partitions stay as they are and
  are declared with their GUIDs, names, types and attributes so disko never changes them.
  In the freed gap: p6, a 1 GB XBOOTLDR (FAT32), and p7, LUKS2 `cryptroot` holding btrfs
  with subvolumes `@root`, `@home`, `@nix`, `@log` (zstd, noatime) and an empty `@swap`.
  The partitions were or will be made by hand (docs/curiosity-install.md); disko is the
  source of the fileSystems and LUKS device, and `--mode mount` for repairs.
- **Unlock**: crypttab `tpm2-device=auto` in the systemd initrd. After the install, a TPM2
  key slot bound to PCR 7 with a PIN, plus the passphrase slot and a recovery key kept off
  the machine. Rests on EXP-20261201-fsf3ac.
- **Boot**: systemd-boot on the ESP at `/efi`, kernels on XBOOTLDR at `/boot`,
  `canTouchEfiVariables = true`; systemd-boot lists Windows Boot Manager itself.
- **Swap**: zram. A swapfile in `@swap` waits for a kernel with hibernation.
- **No auto-login** on the installed system: with the TPM unlocking the disk, GDM's login
  is what guards the session. The live disk keeps auto-login.
- **Two systems from one module**: `nixosConfigurations.curiosity` is the installed system,
  and comin deploys it. `legacyPackages.aarch64-linux.curiosity-live` is the same system
  extended by `machines/_curiosity/live.nix`: the ISO image, no disko, no boot loader, the
  SPARKDATA host key and sandhi identity (ADR-0020, ADR-0023), auto-login, and no comin,
  which would otherwise switch the stick to the installed disk layout.
- **anvesana's kernel declares `efiBootStub`** (passthru only, same kernel derivation):
  NixOS's systemd-boot module asserts it, and `linuxManualConfig` did not set it.

## Consequences
- Supersedes ADR-0020 for the installed system: its host key and `/var/lib` live on the
  encrypted disk, copied there from SPARKDATA once at install. ADR-0020 and ADR-0023 still
  describe curiosity-live.
- Until the install, comin on the running live disk must not see this change: it would
  switch the stick to the installed system. The live disk built from this commit has comin
  off; the stick running now (built 2026-11-16) has it on, so this lands on `deploy/live`
  only once curiosity runs the new curiosity-live or the installed system.
- BitLocker may ask for its recovery key the first time Windows starts through
  systemd-boot (the measured boot chain changed), and again after a systemd-boot update.
- The hardware clock: Windows is set to keep UTC (`RealTimeIsUniversal`), NixOS keeps its
  default.
