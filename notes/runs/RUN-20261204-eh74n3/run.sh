#!/usr/bin/env bash
# EXP-20261204-eh53pk: /flash against /cephfs2 as the home of the sparks' Nix file cache.
# From the repo root on rogue:  notes/runs/RUN-20261204-eh74n3/run.sh
# Pushes from lgspark4 (its proot store holds both closures), fetches on lgspark5 into an empty
# store, so neither host reads what it wrote itself from its page cache. Test caches only:
# nix-cache-exp beside the real cache on each filesystem; all removed at the end.
# Writes results.tsv and log.txt here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
A=lgspark4 B=lgspark5 H=hex
W=/ssd/kumar/flash-exp
FL=/net/flash/flash/kumar CE=/cephfs2/kumar
small=/nix/store/dqdl9rqqxxl5aprgzz0hivk62ypkmkkw-python3-3.14.8-env   # 0.86 GB, 93 paths
big=/nix/store/d12nbsl24x0zml7yrhaijwdc72ha0gsa-python3-3.14.10-env    # 7.7 GB, 117 paths (PyTorch, CUDA)
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
log=$out/log.txt; : >"$log"
r() { s "$@" 2>&1 | tee -a "$log"; }
for h in "$A" "$B"; do s "$h" "mkdir -p $W" && rsync --chmod=u+wx "$here/fc.sh" "$h:$W/"; done

echo "== H1 reachability" | tee -a "$log"
tag=marker-$(date +%s)
pr='printf "RESULT\t%s\tmarker\t%s\t-\t%s\n"'
r "$A" "echo lgspark4 >$FL/$tag && $pr \$(hostname -s) write ok"
for h in lgspark1 "$B" "$H"; do
  r "$h" "cat $FL/$tag >/dev/null 2>&1 && st=seen || st=missing; $pr \$(hostname -s) read \$st"
done
r "$H" "srun -p cpu -n 1 -c 1 --mem=1G -t 5 -J flash-probe bash -c 'cat $FL/$tag >/dev/null 2>&1 && st=seen || st=missing; $pr \$(hostname -s) read-job \$st'"
s "$A" "rm -f $FL/$tag"

echo "== raw speed and small files" | tee -a "$log"
for fs in flash:$FL ceph:$CE; do n=${fs%%:*} d=${fs#*:}
  r "$B" "$W/fc.sh write $n $d"
  r "$A" "$W/fc.sh read $n $d"
done

echo "== H2/H3 push, metadata, fetch" | tee -a "$log"
round() { # round <tag> <closure> <fs:dir>...
  local t=$1 p=$2; shift 2
  for fs in "$@"; do n=${fs%%:*} C=${fs#*:}/nix-cache-exp
    s "$A" "chmod -R u+w $C 2>/dev/null; rm -rf $C"
    r "$A" "$W/fc.sh push $n-$t $C $p"
    r "$B" "$W/fc.sh meta $n-$t $C $p"
    r "$B" "$W/fc.sh fetch $n-$t $C $p"
  done
}
round small1 "$small" flash:$FL ceph:$CE
round small2 "$small" ceph:$CE flash:$FL
round big1 "$big" flash:$FL ceph:$CE

for d in $FL $CE; do s "$A" "chmod -R u+w $d/nix-cache-exp; rm -rf $d/nix-cache-exp"; done
for h in "$A" "$B"; do s "$h" "chmod -R u+w $W 2>/dev/null; rm -rf $W"; done
printf 'host\tstep\tname\tseconds\tdetail\n' >"$out/results.tsv"
grep '^RESULT' "$log" | cut -f2- >>"$out/results.tsv"
column -t -s $'\t' "$out/results.tsv"
