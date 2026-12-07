#!/usr/bin/env bash
# EXP-20261207-k9yf4e: user-level supervisors in place of systemd on lgspark4, under
# /ssd/kumar/sup-exp only. From the repo root on rogue:
#   notes/runs/RUN-20261207-ka0h6n/run.sh
# Every ssh here opens its own connection (no multiplexing), so ending one ends a session.
# Session 1 starts a bare heartbeat, dinit and process-compose (all setsid, inside proot where
# needed) and logs out normally; session 2 starts another heartbeat and is killed from this end.
# Then nobody is logged in to lgspark4 as kumar for WAIT seconds before the checks. Writes
# out.txt and results.txt here (or $YAJNA_RUN_DIR); removes /ssd/kumar/sup-exp at the end.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
A=lgspark4 W=/ssd/kumar/sup-exp WAIT=${WAIT:-150}
log=$out/out.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 -o ControlMaster=no -o ControlPath=none "$@"; }
r() { s "$A" "$W/remote.sh $*" 2>&1 | tr -d '\r' | sed 's/\.lmb\.internal//g' | tee -a "$log"; }
sec() { echo "== $*" | tee -a "$log"; }

sec "setup"
s "$A" "rm -rf $W; mkdir -p $W/lab"
rsync -q --chmod=u+wx "$here/remote.sh" "$A:$W/"
rsync -q --chmod=u+w "$here/lab/flake.nix" "$here/lab/flake.lock" "$A:$W/lab/"
r setup

sec "H1 systemd --user inside proot"
r systemd

sec "H2 start (session 1, normal logout), then session 2 killed from this end"
r sessions
r start
s -tt "$A" "$W/remote.sh startB; sleep 600" </dev/null >>"$log" 2>&1 &
sp=$!
sleep 15
kill -9 "$sp" 2>/dev/null
echo "R killed the ssh client of session 2" | tee -a "$log"
echo "R waiting ${WAIT}s with no session" | tee -a "$log"
sleep "$WAIT"

sec "H2 after the window"
r usermgr
r check
sec "H3 ordering, status, restart"
r order
r status
r restart
r check
sec "H4 cost"
r cost

sec "cleanup"
for f in dinit.log pc.log systemd.log build.log daemon-dinit.log; do
  rsync -q "$A:$W/$f" "$out/" 2>/dev/null && sed -i 's/\.lmb\.internal//g' "$out/$f"
done
r cleanup
sed -i 's/\.lmb\.internal//g' "$log"   # session 2 writes to the log unfiltered
grep -E '^R ' "$log" | tr -d '\r' >"$out/results.txt"
cat "$out/results.txt"
