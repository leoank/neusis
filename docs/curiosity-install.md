# Installing NixOS on curiosity, next to Windows

Stage 1 part E of anvesana's plan (DOC-20261122-327b2e), for the layout in ADR-0024 and
`fleet/labs/anklab/machines/_curiosity/disko.nix`. Before this: C: is archived and checked (parts B and
C), and shrunk to about 250 GB with the freed space left unallocated (part D).

On the shrink: `shrink desired=` is the amount to *remove*, in MB. C: is 1,925,356 MiB, so
for about 250 GB left use `shrink desired=1669356` (the plan's 1,600,000 leaves about 318 GB).

Everything below runs as root on **curiosity-live** (`nix build .#curiosity-live`), with
SPARKDATA plugged in.

## 1. Partitions 6 and 7 in the freed space
```
sudo -i
nix shell nixpkgs#gptfdisk nixpkgs#cryptsetup nixpkgs#btrfs-progs nixpkgs#dosfstools
DISK=/dev/disk/by-id/nvme-SAMSUNG_MZVL22T0HDLB-00BT7_S7CFNF0X415984
sgdisk -p $DISK          # p1-p5 as before; p3 ~250 GB; the free space sits between p3 and p4
```
Start `0` is sgdisk's start of the largest free block, which is that gap; end `0` its end.
The names are what the config mounts by (`disk-nvme-…`), so type them exactly:
```
sgdisk -n 6:0:+1G -t 6:EA00 -c 6:disk-nvme-xbootldr $DISK
sgdisk -n 7:0:0   -t 7:8309 -c 7:disk-nvme-root     $DISK
sgdisk -p $DISK          # p6 and p7 between p3 and p4; p1-p5 unchanged (sgdisk has the kernel reread the table)
```

## 2. Filesystems
```
mkfs.vfat -F 32 -n XBOOTLDR /dev/disk/by-partlabel/disk-nvme-xbootldr
cryptsetup luksFormat --type luks2 /dev/disk/by-partlabel/disk-nvme-root   # the passphrase
cryptsetup open --allow-discards /dev/disk/by-partlabel/disk-nvme-root cryptroot
mkfs.btrfs -L nixos /dev/mapper/cryptroot
mount /dev/mapper/cryptroot /mnt
for s in @root @home @nix @log @swap; do btrfs subvolume create /mnt/$s; done
umount /mnt
```

## 3. Mount as the config does
First move SPARKDATA out of /mnt: the live system mounts it at /mnt/sparkdata, which the new
root on /mnt would hide (and exFAT will not mount the same drive twice). Step 4 reads it from
/run/sd.
```
systemctl stop mnt-sparkdata.automount mnt-sparkdata.mount
mkdir -p /run/sd
mount -t exfat -o ro /dev/disk/by-label/SPARKDATA /run/sd
```
With `cryptroot` still open from step 2, disko mounts the layout under /mnt (mount only; it
never partitions or formats):
```
nix run github:nix-community/disko -- --mode mount --flake github:leoank/neusis#curiosity
```
disko opens LUKS only when `cryptroot` is not open yet, and then reads the passphrase from the
layout's `passwordFile` (/tmp/curiosity-luks-passphrase): reopen it by hand first
(`cryptsetup open --allow-discards /dev/disk/by-partlabel/disk-nvme-root cryptroot`). Never
`--mode destroy` or `disko-install`, which wipe the whole disk.

By hand, the same:
```
o=compress=zstd,noatime
mount -o subvol=@root,$o /dev/mapper/cryptroot /mnt
mkdir -p /mnt/{home,nix,var/log,swap,boot,efi}
mount -o subvol=@home,$o /dev/mapper/cryptroot /mnt/home
mount -o subvol=@nix,$o  /dev/mapper/cryptroot /mnt/nix
mount -o subvol=@log,$o  /dev/mapper/cryptroot /mnt/var/log
mount -o subvol=@swap,noatime /dev/mapper/cryptroot /mnt/swap
mount -o umask=0077 /dev/disk/by-partlabel/disk-nvme-xbootldr /mnt/boot
mount -o umask=0077 /dev/disk/by-partuuid/4756e714-769d-448d-8e8d-a34aec27080a /mnt/efi
```

## 4. The host key and the sandhi identity
The installed system keeps them on the encrypted disk; this is the last time they come from
SPARKDATA (ADR-0024). agenix needs the host key during the install's activation.
```
install -d -m 0755 /mnt/etc/ssh
install -m 0600 /run/sd/config/curiosity/ssh_host_ed25519_key     /mnt/etc/ssh/
install -m 0644 /run/sd/config/curiosity/ssh_host_ed25519_key.pub /mnt/etc/ssh/
install -d -m 0700 /mnt/var/lib/sandhi-ank/leoank
install -m 0600 /run/sd/config/curiosity/sandhi/leoank/tailscaled.state /mnt/var/lib/sandhi-ank/leoank/
umount /run/sd
```
If the new root is already on /mnt, the live mount at /mnt/sparkdata cannot be unmounted
(its path now leads into the new root): unmount the new root first (`umount /mnt/efi
/mnt/boot /mnt/swap /mnt/var/log /mnt/nix /mnt/home; umount /mnt`), then do step 3 again.

## 5. Install
```
nixos-install --flake github:leoank/neusis#curiosity --no-root-passwd
```
ank's password comes from the agenix secret (immutable users), so no prompt for it. The
install registers systemd-boot in the firmware and puts it first:
```
efibootmgr -v            # "Linux Boot Manager" first in BootOrder, "Windows Boot Manager" still there
```
If the entry is missing:
`efibootmgr -c -d /dev/nvme0n1 -p 1 -L "Linux Boot Manager" -l '\EFI\systemd\systemd-bootaa64.efi'`.

Unmount (`umount -R /mnt; cryptsetup close cryptroot`), take the stick out, reboot.

## 6. First boot: the TPM key slot
The first boot asks for the LUKS passphrase. Run EXP-20261201-fsf3ac first (its
`notes/runs/RUN-20261201-fsmbej/run.sh`, as root: `enroll`, then `pcrs` after a Windows boot
and after a reboot). If it holds, enroll the TPM; either way add a recovery key:
```
sudo systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes /dev/disk/by-partlabel/disk-nvme-root
sudo systemd-cryptenroll --recovery-key /dev/disk/by-partlabel/disk-nvme-root   # store it off the machine
```
Secure Boot is off on curiosity, so PCR 7 alone does not stop someone booting their own OS
from getting the TPM to release the key; the PIN does (the TPM limits guesses). Without
`--tpm2-with-pin` the disk unlocks with no input at all.

The fingerprint reader (EXP-20261201-gn4g57) is tried on the installed system too:
`notes/runs/RUN-20261201-gn4gxj/run.sh` as root.

## 7. Windows
- Start it once from the systemd-boot menu. BitLocker may ask for the recovery key, because
  the measured boot chain changed; enter it, then in an elevated PowerShell
  `manage-bde -protectors -disable C: -RebootCount 1` and restart through systemd-boot again.
- `manage-bde -status C:` should say "Protection On" (it was suspended for BIOS 111).
- The clock: Windows keeps the hardware clock in local time, NixOS in UTC. Make Windows use
  UTC: `reg add HKLM\SYSTEM\CurrentControlSet\Control\TimeZoneInformation /v RealTimeIsUniversal /t REG_QWORD /d 1 /f`.

## Afterwards
- comin deploys `nixosConfigurations.curiosity` from `deploy/canary`, with rogue (ADR-0029).
- The live disk stays available: `nix build .#curiosity-live`, written to a stick, with
  SPARKDATA for its host key. It has comin off.
- Hibernation: not possible with the N1X kernel (no `CONFIG_HIBERNATION`). If a kernel gets
  it, a swapfile as big as RAM goes in `/swap` (`btrfs filesystem mkswapfile --size 64g
  /swap/swapfile`), plus `boot.resumeDevice` and the `resume_offset` from
  `btrfs inspect-internal map-swapfile -r /swap/swapfile`.
- Backup: ank's work (`~/workspace`, `~/Projects`, Claude Code's sessions) goes to teraraid3
  every three hours when the lab is reachable, encrypted by restic
  (`fleet/labs/anklab/machines/_curiosity/backup.nix`). To restore here: `sudo restic-lab snapshots`,
  then `sudo restic-lab restore latest --target <dir>`. On a new machine: mount
  `//nfs1.lmb.internal/teraraid3/kumar`, and give restic `backups/curiosity` and the password
  from `agenix view fleet/secrets/ank/curiosityBackupPassword.age`. Without that password the
  backup cannot be read by anyone, so the master identity must survive the laptop.
