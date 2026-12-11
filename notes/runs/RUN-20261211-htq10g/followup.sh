#!/usr/bin/env bash
# EXP-20261211-htkkp0, H2 again: run.sh's sandhi runs failed at "Host key verification failed"
# (ank's known_hosts has no entry for the sandhi name; root's builder ssh had the key pinned).
# The same 256 MB pipe with lgspark4's host key from the registry in a throwaway known_hosts,
# three times per route, interleaved so both see the same network.
#   notes/runs/RUN-20261211-htq10g/followup.sh
# Appends to results.txt and writes followup.txt here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/followup.txt; : >"$log"
ADDR=$(ssh -G lgspark4 2>/dev/null | awk '$1 == "hostname" { print $2 }')
scrub() { sed -E -e "s/$ADDR/<lgspark4>/g" -e 's/\.lmb\.internal//g'; }
r() { echo "R $*" | scrub | tee -a "$log"; }
N=sandhi-lgspark4.leoank.internal
kh=$(mktemp); echo "$N $(nix eval --raw "$repo#neusis.machines.lgspark4.hostPubkey")" >"$kh"
pipe() {   # 256 MB through ssh to $1 (extra ssh options after it), MB/s
  local t0 t1 rc route=$1; shift
  t0=$(python3 -c 'import time; print(time.time())')
  head -c 268435456 /dev/zero | ssh -o BatchMode=yes -o ConnectTimeout=10 "$@" kumar@"$route" 'cat >/dev/null'; rc=$?
  t1=$(python3 -c 'import time; print(time.time())')
  python3 -c "print(f'rc=$rc {256/($t1-$t0):.1f} MB/s in {$t1-$t0:.1f} s')"
}
for i in 1 2 3; do
  r "followup sandhi run $i $(pipe "$N" -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$kh")"
  r "followup lab run $i $(pipe lgspark4)"
done
rm -f "$kh"
grep -E '^R ' "$log" >>"$out/results.txt"
