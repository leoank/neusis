#!/usr/bin/env bash
# EXP-20261203-ct89yt, step 1 on ghost001 (as root): move /srv from the old 150 GB volume
# (label `data`) onto the new 100 GB one terraform attached. The old volume is relabelled
# `data-old` and left intact; it is deleted in OCI only after a check.
#
#   scp notes/runs/RUN-20261203-ctg3xq/srv-migrate.sh ghost001: && ssh -t ghost001 sudo bash srv-migrate.sh
set -euo pipefail

old=$(findmnt -no SOURCE /srv)
new=/dev/sdc

# Refuse unless the disks are what the plan made: /srv on the 150 GB `data` volume, and an
# empty 100 GB disk at $new.
[ "$old" = /dev/sdb ] || { echo "/srv is on $old, expected /dev/sdb" >&2; exit 1; }
[ "$(blkid -s LABEL -o value "$old")" = data ] || { echo "$old is not labelled data" >&2; exit 1; }
[ "$(lsblk -bdno SIZE "$new")" = 107374182400 ] || { echo "$new is not 100 GiB" >&2; exit 1; }
[ -z "$(blkid -o value -s TYPE "$new" || true)" ] || { echo "$new already has a filesystem" >&2; exit 1; }

echo "== format $new"
mkfs.ext4 -q -L data-new "$new"

echo "== stop what uses /srv (and comin, so no deploy runs meanwhile)"
systemctl stop comin.service
systemctl stop saarthi-hub.service victoriametrics.service
systemctl stop nix-daemon.socket nix-daemon.service

echo "== copy"
mkdir -p /mnt/srv-new
mount "$new" /mnt/srv-new
rsync -aHAX --numeric-ids /srv/ /mnt/srv-new/
diff -r --no-dereference /srv /mnt/srv-new && echo "copy identical"
umount /mnt/srv-new
rmdir /mnt/srv-new

echo "== swap labels and remount /srv"
systemctl stop srv.mount
e2label "$old" data-old
e2label "$new" data
udevadm trigger --settle "$old" "$new"
systemctl start srv.mount
findmnt /srv
[ "$(findmnt -no SOURCE /srv)" = "$new" ] || { echo "/srv did not come back on $new" >&2; exit 1; }

echo "== start everything again"
systemctl start nix-daemon.socket saarthi-hub.service victoriametrics.service comin.service
systemctl is-active saarthi-hub victoriametrics nix-daemon.socket comin
df -h /srv
