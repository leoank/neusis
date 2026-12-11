#!/usr/bin/env bash
# EXP-20261211-jrh3xy: what limits rogue (off-site) to lgspark4 at ~2.4 MB/s, the DERP relay or
# rogue's uplink? From the repo root on rogue:
#   notes/runs/RUN-20261211-jrh474/run.sh
# 1 tailscale ping to the lab route's subnet router; 2 rogue's raw upload/download against
# Cloudflare's speed test (64 MB of zeros, three times); 3 the same from lgspark4, outside
# proot; 4 64 MB over sandhi to lgspark4, then both tsnet logs for direct-path lines since.
# Public addresses are replaced by <addr>. Writes out.txt and results.txt here.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/out.txt; : >"$log"
scrub() { sed -E -e 's/\.lmb\.internal//g' -e 's/\b([0-9]{1,3})\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\b/<addr>/g'; }
r() { echo "R $*" | scrub | tee -a "$log"; }
B=67108864
CF=https://speed.cloudflare.com
# curl's own timing: MB/s of the transfer, upload or download
up() { head -c $B /dev/zero | curl -sS -o /dev/null -w '%{speed_upload}' --data-binary @- "$CF/__up" | awk '{ printf "%.1f", $1 / 1e6 }'; }
down() { curl -sS -o /dev/null -w '%{speed_download}' "$CF/__down?bytes=$B" | awk '{ printf "%.1f", $1 / 1e6 }'; }
t0=$(date -u +%Y-%m-%dT%H:%M)

r "1 lab route: $(tailscale ping -c 5 bbaum-pc-5 2>&1 | tail -2 | tr '\n' ' ')"
for i in 1 2 3; do r "2 rogue run $i up $(up) MB/s, down $(down) MB/s"; done
for i in 1 2 3; do
  r "3 lgspark4 run $i $(ssh -o BatchMode=yes lgspark4 "B=$B CF=$CF; \
    u=\$(head -c \$B /dev/zero | curl -sS -o /dev/null -w '%{speed_upload}' --data-binary @- \$CF/__up | awk '{ printf \"%.1f\", \$1 / 1e6 }'); \
    d=\$(curl -sS -o /dev/null -w '%{speed_download}' \"\$CF/__down?bytes=\$B\" | awk '{ printf \"%.1f\", \$1 / 1e6 }'); \
    echo up \$u MB/s, down \$d MB/s" </dev/null 2>&1)"
done
N=sandhi-lgspark4.leoank.internal
kh=$(mktemp); echo "$N $(nix eval --raw "$repo#neusis.machines.lgspark4.hostPubkey")" >"$kh"
s0=$(python3 -c 'import time; print(time.time())')
head -c $B /dev/zero | ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$kh" kumar@$N 'cat >/dev/null'
s1=$(python3 -c 'import time; print(time.time())'); rm -f "$kh"
r "4 sandhi 64 MB: $(python3 -c "print(f'{64/($s1-$s0):.1f} MB/s')")"
r "4 rogue's tsnet since $t0: $(awk -v t="$t0" '$0 >= t' ~/.local/state/sandhi/leoank/tsnet.log 2>/dev/null | grep -ac 'now using') direct-path lines; home $(grep -aoE 'home is now derp-[0-9]+ \([a-z]+\)' ~/.local/state/sandhi/leoank/tsnet.log | tail -1)"
r "4 lgspark4's tsnet: $(ssh -o BatchMode=yes lgspark4 "grep -a 'now using' /ssd/kumar/.neusis/sandhi/leoank/tsnet.log | grep -c ." </dev/null) direct-path lines in all; peers seen direct: $(ssh -o BatchMode=yes lgspark4 "grep -aoE 'node \[[A-Za-z0-9+/]{5}\] d:[0-9a-f]+ now using' /ssd/kumar/.neusis/sandhi/leoank/tsnet.log | cut -c1-12 | sort -u | tr '\n' ' '" </dev/null)"
grep -E '^R ' "$log" >"$out/results.txt"
cat "$out/results.txt"
