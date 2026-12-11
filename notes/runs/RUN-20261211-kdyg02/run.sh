#!/usr/bin/env bash
# EXP-20261211-kdyfte: rogue (off-site) to lgspark4 over sandhi, 64 MB three times, and what the
# tsnet logs say about the path between them. Run once before the peer relay on ghost001 exists
# (`run.sh before`) and once after (`run.sh after`). From the repo root on rogue.
# Addresses are replaced by <addr>. Appends to out.txt and results.txt here (or $YAJNA_RUN_DIR).
set -uo pipefail
phase=${1:?before or after}
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/out.txt
scrub() { sed -E -e 's/\.lmb\.internal//g' -e 's/\b([0-9]{1,3})\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\b/<addr>/g'; }
r() { echo "R $phase $*" | scrub | tee -a "$log"; }
N=sandhi-lgspark4.leoank.internal B=67108864
kh=$(mktemp); echo "$N $(nix eval --raw "$repo#neusis.machines.lgspark4.hostPubkey")" >"$kh"
RL=~/.local/state/sandhi/leoank/tsnet.log SL=/ssd/kumar/.neusis/sandhi/leoank/tsnet.log
r0=$(wc -l <"$RL"); s0=$(ssh -o BatchMode=yes lgspark4 "wc -l <$SL" </dev/null)
for i in 1 2 3; do
  t0=$(python3 -c 'import time; print(time.time())')
  head -c $B /dev/zero | ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$kh" kumar@$N 'cat >/dev/null'
  rc=$?; t1=$(python3 -c 'import time; print(time.time())')
  r "run $i rc=$rc $(python3 -c "print(f'{64/($t1-$t0):.1f} MB/s')")"
done
rm -f "$kh"
# what each side logged about paths while the transfers ran
r "rogue's tsnet: $(tail -n +$((r0 + 1)) "$RL" | grep -aiE 'now using|relay|derp' | sort | uniq -c | sort -rn | head -5 | cut -c1-160 | tr '\n' ';')"
r "lgspark4's tsnet: $(ssh -o BatchMode=yes lgspark4 "tail -n +$((s0 + 1)) $SL | grep -aiE 'now using|relay|derp' | sort | uniq -c | sort -rn | head -5 | cut -c1-160 | tr '\n' ';'" </dev/null)"
grep -E "^R $phase " "$log" >>"$out/results.txt"
