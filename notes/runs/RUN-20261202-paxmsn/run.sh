#!/usr/bin/env bash
# EXP-20261202-paxkzz: heavy compile and CUDA under proot-termux on a spark.
# From the repo root on rogue:  notes/runs/RUN-20261202-paxmsn/run.sh   (SPARK=lgspark4 by default)
# Needs RUN-20261202-p70j5h's setup on that spark (/ssd/kumar/proot-exp: proot-termux, static
# nix, and the store-termux store). Copies cuda/flake.nix and remote.sh there, runs remote.sh
# detached, waits, and fetches results.tsv and the logs into out/ here (or $YAJNA_RUN_DIR).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}/out
H=${SPARK:-lgspark4} E=/ssd/kumar/proot-exp
ssh_() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$H" "$@"; }
ssh_ "test -x $E/bin/termux/bin/proot && test -x $E/bin/nix && test -d $E/store-termux/store" ||
  { echo "no proot-termux setup on $H (run RUN-20261202-p70j5h first)"; exit 1; }
ssh_ "mkdir -p $E/cuda && rm -rf $E/bench-out"
rsync --chmod=u+w "$here/cuda/flake.nix" "$here/cuda/flake.lock" "$H:$E/cuda/"
rsync --chmod=u+wx "$here/remote.sh" "$H:$E/bench.sh"
ssh_ "setsid nohup $E/bench.sh >$E/bench.log 2>&1 </dev/null &"
echo "started on $H"
until ssh_ "test -e $E/bench-out/DONE" 2>/dev/null; do sleep 60; done
mkdir -p "$out"; rsync -r "$H:$E/bench-out/" "$out/"; rsync "$H:$E/bench.log" "$out/"
column -t -s $'\t' "$out/results.tsv"
