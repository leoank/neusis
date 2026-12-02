#!/usr/bin/env bash
# EXP-20261201-gn4g57: does libfprint master's goodixmoc driver enroll and verify a finger on
# curiosity's Goodix 27c6:6090 (a match-on-chip sensor), without disturbing Windows Hello?
#
# Run as root on curiosity (live or installed), from this directory, in a terminal: the
# programs ask which finger to use and wait for touches. The logs go to /var/lib/neusis-runs
# (SPARKDATA on the live disk).
#   sudo bash run.sh
# Then boot Windows and sign in with the fingerprint (Windows Hello); note the result on the
# RUN page.
#
# It builds libfprint master with its example programs (libfprint-master.nix) and runs them
# directly: no fprintd, no system change. The sensor stores prints on the chip, which Windows
# Hello uses too, so:
#   - manage-prints lists what the chip holds and then offers to delete: answer n.
#   - clear-storage is never built or run; it would wipe Windows Hello's prints.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
[ "$(id -u)" = 0 ] || { echo "run as root (USB access to the sensor)" >&2; exit 1; }

# On the installed system its disk keeps the logs; on the live disk only SPARKDATA does.
if [ "$(findmnt -no FSTYPE /)" = tmpfs ]; then
  out=/mnt/sparkdata/runs/RUN-20261201-gn4gxj
else
  out=/var/lib/neusis-runs/RUN-20261201-gn4gxj
fi
mkdir -p "$out"
cd "$out"      # enroll and verify keep the enrolled print in ./test-storage.variant
log="$out/$(date -u +%Y%m%dT%H%M%SZ).log"
exec > >(tee -a "$log") 2>&1

lib=$(nix build --impure --no-link --print-out-paths -f "$here/libfprint-master.nix")
ex=$lib/libexec/libfprint-examples
export G_MESSAGES_DEBUG=libfprint-goodixmoc

step() { printf '\n==== %s\n' "$*"; }

step "the sensor on USB"
grep -l 27c6 /sys/bus/usb/devices/*/idVendor | while read -r f; do d=$(dirname "$f"); echo "$(cat "$d/idVendor"):$(cat "$d/idProduct") $(cat "$d/product")"; done
echo "libfprint: $lib"

step "1. prints on the chip before (answer n when asked to delete)"
"$ex/manage-prints" || echo "manage-prints exited $?"

step "2. enroll: pick a finger (right index is 7), then touch the sensor until it says done"
"$ex/enroll" && enrolled=ok || enrolled=fail

step "3. verify with the same finger: answer y to verify again a few times, then once with another finger (expect NO MATCH), then n"
"$ex/verify" && verified=ok || verified=fail

step "4. prints on the chip after (answer n)"
"$ex/manage-prints" || echo "manage-prints exited $?"

echo "===RESULT=== {\"enroll\":\"$enrolled\",\"verify\":\"$verified\",\"log\":\"$(basename "$log")\"}"
echo
echo "Next: boot Windows and sign in with the fingerprint; record whether Windows Hello still works."
