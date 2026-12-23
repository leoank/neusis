# curiosity's NVMe once NixOS is installed next to Windows (anvesana DOC-20261122-327b2e,
# stage 1 part E). The source of the installed system's fileSystems, LUKS device and swap.
#
# The disk was partitioned by hand, not by disko: the five Windows partitions are MSI's, and
# NixOS lives in the space the Windows shrink freed between C: and WinRE. Partitions 1-5 are
# declared with the GUIDs, names, types and attributes they have on the disk (read on
# 2026-12-01), so disko's create step would leave them as they are: sgdisk cannot create a
# partition that exists and falls back to setting those same values, and the ESP is
# formatted only when it holds no filesystem. Still, never run `disko --mode destroy,...`
# here: it wipes the whole disk, Windows included. To mount for an install or a repair use
# `disko --mode mount`; to create partitions 6 and 7 see docs/curiosity-install.md.
{
  disko.devices.disk.nvme = {
    type = "disk";
    device = "/dev/disk/by-id/nvme-SAMSUNG_MZVL22T0HDLB-00BT7_S7CFNF0X415984";
    content = {
      type = "gpt";
      partitions = {
        # p1: the ESP, shared. Windows Boot Manager and systemd-boot only; NixOS's kernels
        # and initrds go to XBOOTLDR, because 300 MB holds two or three of them at most.
        esp = {
          priority = 1;
          uuid = "4756e714-769d-448d-8e8d-a34aec27080a";
          label = "EFI system partition";
          type = "EF00";
          size = "300M";
          content = {
            type = "filesystem";
            format = "vfat";
            mountpoint = "/efi";
            mountOptions = [ "umask=0077" ];
          };
        };
        # p2-p5: Windows. Never formatted or mounted from here.
        msr = {
          priority = 2;
          uuid = "1d1c182c-4b51-4776-9400-41cee53abcf2";
          label = "Microsoft reserved partition";
          type = "0C01";
          size = "128M";
        };
        # C:, BitLocker. About 250 GB once shrunk (part D); its size on the disk is what
        # Windows left, this number only documents the target.
        windows = {
          priority = 3;
          uuid = "19870b72-8dfd-4af5-bc1a-5c649e1679a9";
          label = "Basic data partition";
          type = "0700";
          size = "250G";
        };
        # p6 (between C: and WinRE on the disk): XBOOTLDR, NixOS's /boot (systemd-boot reads its entries and kernels here).
        # Created in the freed space; `start = "0"` is sgdisk's start of the largest free
        # block, which after the shrink is the gap between C: and WinRE.
        xbootldr = {
          priority = 6;
          type = "EA00";
          start = "0";
          end = "+1G";
          content = {
            type = "filesystem";
            format = "vfat";
            extraArgs = [ "-F" "32" "-n" "XBOOTLDR" ];
            mountpoint = "/boot";
            mountOptions = [ "umask=0077" ];
          };
        };
        # p7: the rest of the gap (`end = "0"` is the end of that block): LUKS2, unlocked by
        # the TPM (PCR 7) with a passphrase as fallback. The TPM key slot is enrolled after
        # the install (docs/curiosity-install.md), not by disko.
        root = {
          priority = 7;
          type = "8309";
          start = "0";
          end = "0";
          content = {
            type = "luks";
            name = "cryptroot";
            # read only while formatting; the install writes the passphrase here first
            passwordFile = "/tmp/curiosity-luks-passphrase";
            settings = {
              allowDiscards = true;
              crypttabExtraOpts = [ "tpm2-device=auto" ];
            };
            content = {
              type = "btrfs";
              extraArgs = [ "-L" "nixos" ];
              subvolumes = {
                "@root" = {
                  mountpoint = "/";
                  mountOptions = [ "compress=zstd" "noatime" ];
                };
                "@home" = {
                  mountpoint = "/home";
                  mountOptions = [ "compress=zstd" "noatime" ];
                };
                "@nix" = {
                  mountpoint = "/nix";
                  mountOptions = [ "compress=zstd" "noatime" ];
                };
                "@log" = {
                  mountpoint = "/var/log";
                  mountOptions = [ "compress=zstd" "noatime" ];
                };
                # Empty for now: swap is zram. Reserved for hibernation, which needs a
                # swapfile as big as RAM; the N1X kernel is built without CONFIG_HIBERNATION
                # (anvesana nix/kernel/config-7.0.0-1022-nvidia), so that waits for a kernel
                # that has it. btrfs sets swapfiles NOCOW itself (`btrfs filesystem mkswapfile`).
                "@swap" = {
                  mountpoint = "/swap";
                  mountOptions = [ "noatime" ];
                };
              };
            };
          };
        };
        # p4, p5: after the gap on the disk. A priority is the partition's number (disko
        # passes its place in priority order to sgdisk), so these must stay 4 and 5 and the
        # new partitions 6 and 7: with another numbering, sgdisk's fallback would retype and
        # rename a Windows partition.
        winre = {
          priority = 4;
          uuid = "e34a5960-e9f7-45f9-9d3b-3144956cc6b7";
          label = "Basic data partition";
          type = "2700";
          size = "1100M";
          attributes = [ 0 63 ];
        };
        bios-rvy = {
          priority = 5;
          uuid = "73a337fd-ab62-4e87-93c4-870397b0cc43";
          label = "Basic data partition";
          type = "2700";
          size = "26G";
          attributes = [ 0 63 ];
        };
      };
    };
  };
}
