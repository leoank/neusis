#!/usr/bin/env bash
# EXP-20261202-szdwjv: the prune script against a staged cache. From the repo root on rogue:
#   notes/runs/RUN-20261202-szer23/run.sh
# Needs proot-termux on lgspark4 and lgspark5 (RUN-20261202-p70j5h) and the key lmb-cache-1 in
# ~/.config/nix (RUN-20261202-rae3w2). Writes lab/salt, copies lab/, prune-test.sh and
# scripts/nix-file-cache-prune.py to both sparks, stages on lgspark4, prunes, verifies, fetches
# on lgspark5, cleans up, and fetches out/ here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}/out; mkdir -p "$out"
A=lgspark4 B=lgspark5 E=/ssd/kumar/proot-exp/prunetest
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
date +%s >"$here/lab/salt"
for h in "$A" "$B"; do
  s "$h" "rm -rf $E && mkdir -p $E/lab"
  rsync --chmod=u+w "$here/lab/flake.nix" "$here/lab/flake.lock" "$here/lab/salt" "$h:$E/lab/"
  rsync --chmod=u+wx "$here/prune-test.sh" "$here/../../../scripts/nix-file-cache-prune.py" "$h:$E/"
done
s "$A" "$E/prune-test.sh stage && $E/prune-test.sh prune && $E/prune-test.sh prune --apply && $E/prune-test.sh prune && $E/prune-test.sh verify"
s "$B" "$E/prune-test.sh fetch hello-lab; $E/prune-test.sh fetch big2"
s "$A" "$E/prune-test.sh clean"
for h in "$A" "$B"; do rsync -r "$h:$E/out/" "$out/"; done
cat "$out"/*.tsv | column -t -s $'\t'
