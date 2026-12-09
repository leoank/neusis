#!/usr/bin/env bash
# EXP-20261209-ep4v62: push spark home generations to the /flash lab cache and see what another
# spark still has to build. From the repo root on rogue, once lgspark4 and lgspark5 run the same
# commit's homes:
#   notes/runs/RUN-20261209-epdpq3/run.sh [commit]      (default: the pushed main's short hash)
# 1. lgspark4 dry-runs ank@lgspark5's activation package (before any push)
# 2. lgspark5 pushes its current generation's closure (template push_closure, outside proot), timed
# 3. lgspark4 dry-runs ank@lgspark5's activation package again
# 4. lgspark4 pushes its own generation (the sibling increment), timed
# The cache is measured from its narinfos (FileSize, NarSize), since du lags on /flash.
# Writes out.txt and results.txt here (or $YAJNA_RUN_DIR). Pushes stay: they are wanted, and
# the prune on lgspark5 ages them out.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
REV=${1:-$(git rev-parse --short origin/main)}
log=$out/out.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@" 2>&1 | tr -d '\r' | sed 's/\.lmb\.internal//g'; }
sec() { echo "== $*" | tee -a "$log"; }
r() { echo "R $*" | tee -a "$log"; }
ENV='. /cephfs/kumar/nix-tools/templates/spark-nix.sh >/dev/null 2>&1'
C=/net/flash/flash/kumar/nix-cache

cache() {   # paths, compressed MB, NAR MB in the cache
  s lgspark4 "python3 - $C <<'EOF'
import glob, sys
n = f = z = 0
for p in glob.glob(sys.argv[1] + '/*.narinfo'):
    n += 1
    for l in open(p):
        k, _, v = l.partition(': ')
        if k == 'FileSize': f += int(v)
        if k == 'NarSize': z += int(v)
print(n, round(f / 1e6), round(z / 1e6))
EOF"
}
gen() {   # the current home-manager generation of a spark
  s "$1" '~/.neusis/hosts/$(hostname -s)/bin/launcher -c "readlink -f ~/.local/state/nix/profiles/home-manager"' | tail -1
}
dry() {   # what lgspark4 would build and fetch for ank@lgspark5
  s lgspark4 "$ENV; nix build --dry-run 'github:leoank/neusis/$REV#homeConfigurations.\"ank@lgspark5\".activationPackage'" >"$out/dry-$1.txt"
  local b f
  b=$(grep -oE 'these [0-9]+ derivations? will be built' "$out/dry-$1.txt" | grep -oE '[0-9]+' || echo 0)
  f=$(grep -oE 'these [0-9]+ paths? will be fetched[^:]*' "$out/dry-$1.txt" || echo "0 fetched")
  r "dry-$1 built=$b fetched=[$f]"
  grep -E '^\s+/nix/store/.*\.drv$' "$out/dry-$1.txt" | sed 's#.*/nix/store/[a-z0-9]*-##' | sort | tee -a "$log" | sed 's/^/  /'
}
push() {   # push a spark's generation, timed; closure size; cache before and after
  local h=$1 g t0 t1
  g=$(gen "$h")
  r "push $h generation ${g##*/}"
  r "push $h closure $(s "$h" "$ENV; nix path-info -r $g | wc -l") paths, $(s "$h" "$ENV; nix path-info -rS --json $g | python3 -c 'import json,sys; d=json.load(sys.stdin); d=d.values() if isinstance(d,dict) else d; print(round(sum(x[\"narSize\"] for x in d)/1e6))'") MB NAR"
  r "push $h cache before: $(cache) (paths, MB compressed, MB NAR)"
  t0=$(date +%s)
  s "$h" "$ENV; push_closure $g" | tail -1 >>"$log"
  t1=$(date +%s)
  r "push $h took $((t1 - t0)) s"
  r "push $h cache after: $(cache)"
}

sec "commit $REV"
r "commit $REV"
sec "1 dry run before any push"; dry before
sec "2 lgspark5 pushes"; push lgspark5
sec "3 dry run after"; dry after
sec "4 lgspark4 pushes (sibling increment)"; push lgspark4
grep -E '^R ' "$log" >"$out/results.txt"
cat "$out/results.txt"
