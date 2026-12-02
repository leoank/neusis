#!/usr/bin/env bash
# EXP-20261202-rabxdn: the Ceph cache follow-ups. From the repo root on rogue:
#   notes/runs/RUN-20261202-rae3w2/run.sh
# Needs the proot-termux setup (RUN-20261202-p70j5h) on lgspark1, 4 and 5 and the SLURM tools on
# Ceph (RUN-20261202-pgkws3). Writes lab/salt, copies lab/ and cache2.sh to each spark and to Ceph
# (through hex), runs H1-H5 against /cephfs/kumar/nix-cache-exp, and fetches every out/ here
# (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}/out; mkdir -p "$out"
A=lgspark4 B=lgspark5 V=lgspark1 H=hex
E=/ssd/kumar/proot-exp/cache2 T=/cephfs/kumar/nix-tools/cache2
want() { [ -z "${ONLY:-}" ] || [[ " $ONLY " == *" $1 "* ]]; }   # ONLY="h1 h4": just those
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
date +%s >"$here/lab/salt"; echo "salt $(cat "$here/lab/salt")"
for h in "$A" "$B" "$V"; do
  s "$h" "rm -rf $E && mkdir -p $E/lab"
  rsync --chmod=u+w "$here/lab/flake.nix" "$here/lab/flake.lock" "$here/lab/salt" "$h:$E/lab/"
  rsync --chmod=u+wx "$here/cache2.sh" "$h:$E/"
done
s "$H" "rm -rf $T && mkdir -p $T/lab"
rsync --chmod=u+w "$here/lab/flake.nix" "$here/lab/flake.lock" "$here/lab/salt" "$H:$T/lab/"
rsync --chmod=u+wx "$here/cache2.sh" "$H:$T/"

s "$A" "$E/cache2.sh key; $E/cache2.sh wipe"
if want h1; then
echo "== H1 push only what upstream lacks"
s "$A" "$E/cache2.sh build hello-lab && $E/cache2.sh push hello-lab"
s "$B" "$E/cache2.sh fetch hello-lab"
fi
if want h2; then
echo "== H2 two writers at once"
s "$A" "$E/cache2.sh build big1 big2 big3 big4 big5" & s "$B" "$E/cache2.sh build big1 big2 big3 big4 big5" & wait
at=$(( $(date +%s) + 15 ))
s "$A" "$E/cache2.sh sync-push $at big1 big2 big3 big4 big5" & s "$B" "$E/cache2.sh sync-push $at big1 big2 big3 big4 big5" & wait
s "$V" "$E/cache2.sh verify; for i in 1 2 3 4 5; do $E/cache2.sh fetch big\$i; done"
fi
if want h3; then
echo "== H3 pruning"
s "$A" "$E/cache2.sh build top && $E/cache2.sh push top && $E/cache2.sh prune dep"
s "$B" "$E/cache2.sh fetch top"
s "$V" "$E/cache2.sh verify"
fi
if want h4; then
echo "== H4 SLURM: push from one node, fetch on another"
s "$H" "srun -p cpu -n 1 -c 4 --mem=8G -t 30 -J nix-cache-a bash -c '$T/cache2.sh build hello-lab && $T/cache2.sh push hello-lab; hostname -s >$T/out/node-a'"
na=$(s "$H" "cat $T/out/node-a")
s "$H" "srun -p cpu -n 1 -c 4 --mem=8G -t 30 -x $na -J nix-cache-b $T/cache2.sh fetch hello-lab"
fi
if want h5; then
echo "== H5 a missing cache directory"
s "$V" "$E/cache2.sh missing /nonexistent/nix-cache; $E/cache2.sh missing /cephfs/kumar/nix-cache-typo; rm -rf /cephfs/kumar/nix-cache-typo  # nix makes a cache skeleton there (attempt 2)"
s "$V" "$E/cache2.sh verify"

fi
for h in "$A" "$B" "$V"; do rsync -r "$h:$E/out/" "$out/"; done
rsync -r "$H:$T/out/" "$out/"
cat "$out"/*.tsv | column -t -s $'\t'
