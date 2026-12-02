#!/usr/bin/env bash
# EXP-20261202-p70j2j (S6): proot-termux on lgspark4 and lgspark5, with the scripts of
# RUN-20261202-jxehjd unchanged (same binaries, flakes and six tests), then the store paths
# compared with lgspark1's run. From the repo root on rogue:
#   notes/runs/RUN-20261202-p70j5h/run.sh [host...]     (default: lgspark4 lgspark5)
# Each host's results land in out-<host>/ here (or under $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
base=${YAJNA_RUN_DIR:-$here}
prev=$here/../RUN-20261202-jxehjd
hosts=("$@"); [ ${#hosts[@]} -eq 0 ] && hosts=(lgspark4 lgspark5)

for h in "${hosts[@]}"; do
  ssh -o BatchMode=yes "$h" 'ls -ld /ssd; mkdir -p /ssd/kumar && echo "/ssd/kumar ok"' >"$base/ssd-$h.txt" 2>&1
  # both hosts at once: each run.sh waits for its own host
  SPARK=$h YAJNA_RUN_DIR="$base/out-$h" "$prev/run.sh" termux >"$base/run-$h.log" 2>&1 &
  mkdir -p "$base/out-$h"
done
wait

# the same flakes must give the same paths everywhere (lgspark1's run is the reference)
hmpath() { grep -oE '/nix/store/[a-z0-9]{32}-home-manager-generation' "$1" 2>/dev/null | tail -1; }
pypath() { grep -oE "/nix/store/[a-z0-9]{32}-python3-[0-9.]+-env" "$1" 2>/dev/null | sort -u | head -1; }
{
  printf 'host\thm-generation\tpython-env\n'
  printf 'lgspark1\t%s\t%s\n' "$(hmpath "$prev/out/termux.hm-build.log")" "$(pypath "$prev/out/termux.pydev.log")"
  for h in "${hosts[@]}"; do
    printf '%s\t%s\t%s\n' "$h" "$(hmpath "$base/out-$h/out/termux.hm-build.log")" "$(pypath "$base/out-$h/out/termux.pydev.log")"
  done
} >"$base/paths.tsv"
for h in "${hosts[@]}"; do echo "== $h"; column -t -s $'\t' "$base/out-$h/out/results.tsv" 2>/dev/null || tail -5 "$base/run-$h.log"; done
echo "== store paths"; column -t -s $'\t' "$base/paths.tsv"
