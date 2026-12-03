#!/usr/bin/env bash
# EXP-20261203-ct89yt, step 2 on ghost001 (as root): after OCI grew the boot volume to 100 GB,
# make the kernel see it, grow the root partition (sda2) and its ext4, all online.
#
#   scp notes/runs/RUN-20261203-ctg3xq/boot-grow.sh ghost001: && ssh -t ghost001 sudo bash boot-grow.sh
set -euo pipefail
[ "$(findmnt -no SOURCE /)" = /dev/sda2 ] || { echo "/ is not on /dev/sda2" >&2; exit 1; }

echo "== rescan sda"
echo 1 > /sys/class/block/sda/device/rescan
udevadm settle
lsblk -o NAME,SIZE /dev/sda
[ "$(lsblk -bdno SIZE /dev/sda)" -gt $((60 * 1024 * 1024 * 1024)) ] || { echo "sda still looks 50 GB" >&2; exit 1; }

echo "== grow partition 2 and its filesystem"
nix shell nixpkgs#cloud-utils nixpkgs#gptfdisk -c growpart /dev/sda 2
resize2fs /dev/sda2
df -h /
