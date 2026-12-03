#!/usr/bin/env bash
# EXP-20261203-07bzhm: the guide's templates against the Ceph cache. From the repo root on rogue:
#   notes/runs/RUN-20261203-07czmr/run.sh
# Needs the SLURM tools and pydev/ on Ceph (RUN-20261202-pgkws3), proot-termux on lgspark5
# (RUN-20261202-p70j5h) and lmb-cache-1 in ~/.config/nix (RUN-20261202-rae3w2).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../../.." && pwd)
out=${YAJNA_RUN_DIR:-$here}/out; mkdir -p "$out"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
T=/cephfs/kumar/nix-tools M=/cephfs/kumar/nix-tools/templates C=/cephfs2/kumar/nix-cache
s hex "mkdir -p $M $C"
rsync --chmod=u+wx "$root/docs/lmb/nix-job.sbatch" "$root/docs/lmb/spark-nix.sh" "$root/scripts/nix-file-cache-prune.py" "$here/check.sh" "hex:$M/"
cmd="bash $M/check.sh"
# ONLY=b (attempt 2): job B alone, against what attempt 1's job A put in the cache
if [ "${ONLY:-}" = b ]; then cp -f "$out/attempt-1/job-a.log" "$out/job-a.log"; else
echo "== H1 job A"
s hex "cd $M && FLAKE=path:$T/pydev sbatch --wait -o $M/job-a.log nix-job.sbatch $cmd"; rsync "hex:$M/job-a.log" "$out/"
fi
# the node's name, not line 1 (attempt 1: nix-user-chroot's /ceph.backup error came first)
na=$(grep -m1 -oE '^node [a-z0-9]+|^fm[bg][0-9]+$' "$out/job-a.log" | sed 's/^node //')
echo "== H2 job B, not on $na"
s hex "cd $M && FLAKE=path:$T/pydev sbatch --wait -x $na -o $M/job-b.log nix-job.sbatch $cmd"; rsync "hex:$M/job-b.log" "$out/"
for j in a b; do
  l=$out/job-$j.log
  printf '%s\t%s\n' "job-$j" "node $(grep -m1 -oE '^node [a-z0-9]+|^fm[bg][0-9]+$' "$l" | sed 's/^node //'); $(grep -m1 '^numpy' "$l"); from ceph $(grep -c "from 'file://" "$l"), from cache.nixos.org $(grep -c "from 'https://cache.nixos.org" "$l"), built $(grep -c "^building '" "$l")" | tee -a "$out/results.tsv"
done
[ "${ONLY:-}" = b ] && exit 0
echo "== H3 spark"
s lgspark5 "mkdir -p /ssd/kumar/templates-test"
rsync --chmod=u+w "$root/docs/lmb/spark-nix.sh" lgspark5:/ssd/kumar/templates-test/
rsync -r --chmod=u+w "$root/notes/runs/RUN-20261202-jxehjd/pydev-test" lgspark5:/ssd/kumar/templates-test/
s lgspark5 'bash -c '"'"'. /ssd/kumar/templates-test/spark-nix.sh
  F=path:/ssd/kumar/templates-test/pydev-test
  nix develop --profile /ssd/kumar/templates-test/dev "$F" -c python -c "import numpy; print(\"numpy\", numpy.__version__)" 2>&1 | tail -1
  d=$(nix path-info /ssd/kumar/templates-test/dev)
  push_closure "$d" >/dev/null 2>&1 && echo "pushed $(nix path-info -r "$d" | wc -l) paths"
  nix path-info --sigs --store "file://$LMB_CACHE" "$d" | grep -o "lmb-cache-1:" | head -1'"'"'' 2>&1 | tee "$out/spark.log"
printf '%s\t%s\n' spark "$(tr '\n' ' ' <"$out/spark.log")" | tee -a "$out/results.tsv"
echo "== H4 prune dry run"
s hex "python3 $M/nix-file-cache-prune.py $C --older-than 7" | tee "$out/prune.log"
printf '%s\t%s\n' prune "$(head -2 "$out/prune.log" | tr '\n' ' ')" | tee -a "$out/results.tsv"
s hex "du -sh $C; ls $C | wc -l" | tee -a "$out/prune.log"
