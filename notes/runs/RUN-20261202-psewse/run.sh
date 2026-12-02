#!/usr/bin/env bash
# EXP-20261202-psew1a: CUDA from cache.nixos-cuda.org in a SLURM GPU job. From the repo root on rogue:
#   notes/runs/RUN-20261202-psewse/run.sh     (SUBMIT=hex, GRES=gpu:rtx2080ti:1 by default)
# Needs /cephfs/kumar/nix-tools from RUN-20261202-pgkws3 (static nix, nix-user-chroot). Puts
# cuda/ and gpu-job.sh there, runs the job with srun on the gpu partition (1 GPU, 8 CPUs, 32 GB,
# 30 min), and fetches its results into out/ here (or $YAJNA_RUN_DIR).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}/out
H=${SUBMIT:-hex} T=/cephfs/kumar/nix-tools G=${GRES:-gpu:rtx2080ti:1}
ssh -o BatchMode=yes "$H" "test -x $T/nix && test -x $T/nix-user-chroot && mkdir -p $T/cuda"
rsync --chmod=u+w "$here/cuda/flake.nix" "$here/cuda/flake.lock" "$H:$T/cuda/"
rsync --chmod=u+wx "$here/gpu-job.sh" "$H:$T/"
job=$(ssh -o BatchMode=yes "$H" "srun -p gpu --gres=$G -n 1 -c 8 --mem=32G -t 30 -J nix-gpu bash -c 'bash $T/gpu-job.sh >/dev/null 2>&1; echo \$SLURM_JOB_ID'")
echo "job $job done"
mkdir -p "$out"; rsync -r "$H:$T/out-gpu-$job/" "$out/"
cat "$out/node.txt"; column -t -s $'\t' "$out/results.tsv"
