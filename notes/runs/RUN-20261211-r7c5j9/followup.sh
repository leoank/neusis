#!/usr/bin/env bash
# EXP-20261211-r7c47h, follow-up: one flow to ghost001 (152 ms) and to lgspark4 (55 ms, direct on
# the college network) ran at the same ~14 MB/s, so the cap looks per-flow and not RTT-bound.
# Sample the CPU of rogue's sandhi (the userspace TCP stack and WireGuard every leoank byte
# crosses) and of the ssh client every second during one 128 MB flow to lgspark4, then four.
#   notes/runs/RUN-20261211-r7c5j9/followup.sh
# Appends to results.txt and writes followup.txt here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/followup.txt; : >"$log"
r() { echo "R $*" | tee -a "$log"; }
S=sandhi-lgspark4.leoank.internal
kh=$(mktemp); echo "$S $(nix eval --raw "$repo#neusis.machines.lgspark4.hostPubkey")" >"$kh"
o=(-o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$kh")
sp=$(pgrep -x sandhi | head -1)
r "sandhi pid ${sp:-none}; cores $(sysctl -n hw.ncpu)"
sample() {   # sample <seconds>: max and mean %CPU of sandhi, and of ssh clients
  local s=() c=() i
  for ((i = 0; i < $1; i++)); do
    s+=("$(ps -o %cpu= -p "$sp" | tr -d ' ')")
    c+=("$(ps -A -o %cpu=,comm= | awk '$2 ~ /(^|\/)ssh$/ { t += $1 } END { print t + 0 }')")
    sleep 1
  done
  printf '%s\n' "${s[@]}" | sort -n | awk '{ a[NR] = $1; t += $1 } END { printf "sandhi max %.0f%% mean %.0f%%", a[NR], t / NR }'
  printf '%s\n' "${c[@]}" | sort -n | awk '{ a[NR] = $1; t += $1 } END { printf "; ssh max %.0f%% mean %.0f%%", a[NR], t / NR }'
}
now() { python3 -c 'import time; print(time.time())'; }
t0=$(now)
head -c $((128 * 1048576)) /dev/zero | ssh "${o[@]}" kumar@$S 'cat >/dev/null' &
sleep 2; cpu=$(sample 5); wait; t1=$(now)
r "one flow 128 MB: $(python3 -c "print(f'{128/($t1-$t0):.1f}')") MB/s; $cpu"
t0=$(now)
for j in 1 2 3 4; do head -c $((64 * 1048576)) /dev/zero | ssh "${o[@]}" kumar@$S 'cat >/dev/null' & done
sleep 2; cpu=$(sample 5); wait; t1=$(now)
r "four flows 4x64 MB: aggregate $(python3 -c "print(f'{256/($t1-$t0):.1f}')") MB/s; $cpu"
rm -f "$kh"
grep -E '^R ' "$log" >>"$out/results.txt"
