#!/usr/bin/env bash
# EXP-20261211-r7c47h: where is the ~7 MB/s through the peer relay set? From the repo root on
# rogue (it needs sandhi's TUN and ank's ssh keys):
#   notes/runs/RUN-20261211-r7c5j9/run.sh
# 1 baselines (Cloudflare up/down, ping over sandhi to ghost001 and lgspark4); 2 one 64 MB ssh
# flow to ghost001 (direct on leoank) and to lgspark4 (relayed); 3 four parallel 32 MB flows to
# lgspark4; 4 the relay's allocations meanwhile. Addresses are replaced by <addr>.
# Writes out.txt and results.txt here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/out.txt; : >"$log"
scrub() { sed -E -e 's/\.lmb\.internal//g' -e 's/\b([0-9]{1,3})\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\b/<addr>/g'; }
r() { echo "R $*" | scrub | tee -a "$log"; }
G=sandhi-ghost001.leoank.internal S=sandhi-lgspark4.leoank.internal
kh=$(mktemp)
echo "$G $(nix eval --raw "$repo#neusis.machines.ghost001.hostPubkey")" >>"$kh"
echo "$S $(nix eval --raw "$repo#neusis.machines.lgspark4.hostPubkey")" >>"$kh"
o=(-o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$kh")
now() { python3 -c 'import time; print(time.time())'; }
flow() {   # flow <user@host> <MB>: MB/s of one ssh stream of zeros
  local t0 t1; t0=$(now)
  head -c $(($2 * 1048576)) /dev/zero | ssh "${o[@]}" "$1" 'cat >/dev/null'
  t1=$(now); python3 -c "print(f'{$2/($t1-$t0):.1f}')"
}
CF=https://speed.cloudflare.com B=67108864

r "1 rogue up $(head -c $B /dev/zero | curl -sS -o /dev/null -w '%{speed_upload}' --data-binary @- $CF/__up | awk '{ printf "%.1f", $1 / 1e6 }') MB/s, down $(curl -sS -o /dev/null -w '%{speed_download}' "$CF/__down?bytes=$B" | awk '{ printf "%.1f", $1 / 1e6 }') MB/s"
r "1 ping ghost001: $(ping -c 10 -q $G 2>&1 | tail -1)"
r "1 ping lgspark4: $(ping -c 10 -q $S 2>&1 | tail -1)"
flow kumar@$S 8 >/dev/null   # settle the relayed path first (the first transfer is slow)
for i in 1 2; do
  r "2 one flow, ghost001 run $i: $(flow ank@$G 64) MB/s"
  r "2 one flow, lgspark4 run $i: $(flow kumar@$S 64) MB/s"
done
for i in 1 2; do
  t0=$(now)
  for j in 1 2 3 4; do flow kumar@$S 32 >"$out/par.$j" & done; wait
  t1=$(now)
  r "3 four flows to lgspark4 run $i: each $(cat "$out"/par.* | tr '\n' ' ')MB/s; aggregate $(python3 -c "print(f'{128/($t1-$t0):.1f}')") MB/s"
done
rm -f "$out"/par.* "$kh"
r "4 relay allocations in the last 10 min: $(ssh -o BatchMode=yes root@ghost001 "journalctl -u tailscale-relay-leoank --since '-10min' --no-pager | grep -c 'allocated endpoint'" </dev/null)"
grep -E '^R ' "$log" >"$out/results.txt"
