#!/usr/bin/env bash
# EXP-20261202-pfp5z8, second run: a flake in a SLURM job. From the repo root on rogue:
#   notes/runs/RUN-20261202-pgkws3/run.sh      (SUBMIT=hex by default)
# Builds bins/ (static nix, nix-user-chroot), puts them, pydev/ and job.sh on Ceph through the
# submit host, runs job.sh with srun (cpu partition, 1 task, 8 CPUs, 16 GB, 30 min), and fetches
# its results into out/ here (or $YAJNA_RUN_DIR).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}/out
H=${SUBMIT:-hex} T=/cephfs/kumar/nix-tools
b() { nix build --no-link --print-out-paths "path:$here/bins#packages.x86_64-linux.$1" | grep -v -- '-man$\|-doc$'; }
nx=$(b nix); nuc=$(b nix-user-chroot)
ssh -o BatchMode=yes "$H" "mkdir -p $T/pydev"
rsync -L --chmod=u+wx "$nx/bin/nix" "$nuc/bin/nix-user-chroot" "$here/job.sh" "$H:$T/"
rsync --chmod=u+w "$here/pydev/flake.nix" "$here/pydev/flake.lock" "$H:$T/pydev/"
job=$(ssh -o BatchMode=yes "$H" "srun -p cpu -n 1 -c 8 --mem=16G -t 30 -J nix-flake bash -c 'bash $T/job.sh >/dev/null 2>&1; echo \$SLURM_JOB_ID'")
echo "job $job done"
mkdir -p "$out"; rsync -r "$H:$T/out-$job/" "$out/"
cat "$out/node.txt"; column -t -s $'\t' "$out/results.tsv"
