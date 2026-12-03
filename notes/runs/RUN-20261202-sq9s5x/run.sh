#!/usr/bin/env bash
# EXP-20261202-sq8s2g: link speeds and throughput between the lab machines. From the repo root on
# rogue:  notes/runs/RUN-20261202-sq9s5x/run.sh
# Builds static iperf3 (bins/), copies it and probe.sh to each spark's /ssd/kumar/nettest and to
# /cephfs/kumar/nix-tools/nettest (for hex, hal, max and the cluster node), starts an iperf3
# server on lgspark4 (port 5201), runs probe.sh on every host in turn (the node through a
# 10-minute srun), stops the server, and writes results.tsv here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}; tsv=$out/results.tsv
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
# the package has a -man output too; keep only the binary's (attempt 1 glued both into one path)
b() { nix build --no-link --print-out-paths "path:$here/bins#packages.$1.iperf3" | grep -v -- '-man$'; }
ia=$(b aarch64-linux)/bin/iperf3 ix=$(b x86_64-linux)/bin/iperf3
SV=lgspark4 E=/ssd/kumar/nettest T=/cephfs/kumar/nix-tools/nettest
for h in lgspark4 lgspark5 lgspark1; do
  s "$h" "mkdir -p $E"; rsync -L --chmod=u+wx "$ia" "$here/probe.sh" "$h:$E/"; done
s hex "mkdir -p $T"; rsync -L --chmod=u+wx "$ix" "$here/probe.sh" "hex:$T/"
printf 'host\tstep\tvalue\n' >"$tsv"
s "$SV" "pkill -u \$USER -x iperf3; $E/iperf3 -s -p 5201 -D --logfile $E/server.log && sleep 1 && echo server up"
s "$SV" "bash $E/probe.sh $E/iperf3 - 1" | tee -a "$tsv"
for h in lgspark5 lgspark1; do s "$h" "bash $E/probe.sh $E/iperf3 $SV 0" | tee -a "$tsv"; done
s hex "bash $T/probe.sh $T/iperf3 $SV 1" | tee -a "$tsv"
for h in hal max; do s "$h" "bash $T/probe.sh $T/iperf3 $SV 0" | tee -a "$tsv"; done
s hex "srun -p cpu -n 1 -c 4 --mem=4G -t 10 -J nettest bash $T/probe.sh $T/iperf3 $SV 1" | tee -a "$tsv"
s "$SV" "pkill -u \$USER -x iperf3; echo server stopped"
column -t -s $'\t' "$tsv"
