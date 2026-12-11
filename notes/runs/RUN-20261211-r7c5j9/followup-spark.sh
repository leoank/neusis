#!/usr/bin/env bash
# EXP-20261211-r7c47h, the spark's end: lgspark4's sandhi runs inside proot (ptrace on every
# syscall). Sample its CPU, its proot tracer's and sshd's on the spark during one 128 MB flow
# from rogue.   notes/runs/RUN-20261211-r7c5j9/followup-spark.sh
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/followup-spark.txt; : >"$log"
r() { echo "R $*" | tee -a "$log"; }
S=sandhi-lgspark4.leoank.internal
kh=$(mktemp); echo "$S $(nix eval --raw "$repo#neusis.machines.lgspark4.hostPubkey")" >"$kh"
now() { python3 -c 'import time; print(time.time())'; }
t0=$(now)
head -c $((128 * 1048576)) /dev/zero | ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$kh" kumar@$S 'cat >/dev/null' &
sleep 2
r "spark: $(ssh -o BatchMode=yes lgspark4 'top -b -n 2 -d 3 -u kumar | awk "/^top -/ { n++ } n == 2 && \$1 ~ /^[0-9]+\$/ && \$9 + 0 > 3 { printf \"%s %s%%; \", \$12, \$9 }"' </dev/null)"
wait; t1=$(now)
r "flow: $(python3 -c "print(f'{128/($t1-$t0):.1f}')") MB/s"
rm -f "$kh"
grep -E '^R ' "$log" >>"$out/results.txt"
