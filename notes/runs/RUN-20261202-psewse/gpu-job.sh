#!/usr/bin/env bash
# Runs IN a SLURM GPU job (EXP-20261202-psew1a): CUDA programs from cache.nixos-cuda.org under
# nix-user-chroot, store in the job's SLURM_TMPDIR, the node's NVIDIA driver libraries put on
# LD_LIBRARY_PATH (ahead of the /run/opengl-driver/lib in nixpkgs' CUDA RUNPATHs; /run cannot
# be extended inside nix-user-chroot). Tools and flakes come from Ceph ($T).
set -uo pipefail
T=/cephfs/$USER/nix-tools
S=${SLURM_TMPDIR:-${TMPDIR:-/tmp}}/nix-root
o=$T/out-gpu-${SLURM_JOB_ID:-manual}; mkdir -p "$o"; tsv=$o/results.tsv
printf 'step\tstatus\tseconds\tdetail\n' >"$tsv"
rec() { printf '%s\t%s\t%s\t%s\n' "$@" | tee -a "$tsv"; }
mkdir -p "$S" "$S/.cache" || exit 1
export XDG_CACHE_HOME=$S/.cache NIX_USER_CONF_FILES=$S/.nix.conf
for c in /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt; do
  [ -r "$c" ] && { export NIX_SSL_CERT_FILE=$c; break; }; done
export NIX_CONFIG=$'experimental-features = nix-command flakes\nsandbox = true\nsandbox-fallback = false\nmax-jobs = auto\nstore = local\nextra-substituters = https://cache.nixos-cuda.org\nextra-trusted-public-keys = cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M='
# only the driver's libraries
D=${SLURM_TMPDIR:-/tmp}/nvidia-driver; mkdir -p "$D"
for l in /usr/lib64/libcuda.so* /usr/lib64/libnvidia-*.so* /usr/lib64/libnvcuvid.so*; do [ -e "$l" ] && ln -sf "$l" "$D/"; done
export LD_LIBRARY_PATH=$D
{ echo "node $(hostname -s), job ${SLURM_JOB_ID:-}, gpus ${CUDA_VISIBLE_DEVICES:-?}"
  nvidia-smi --query-gpu=name,driver_version,compute_cap --format=csv,noheader; ls "$D" | wc -l | sed 's/$/ driver libraries linked/'; } >"$o/node.txt" 2>&1
in=("$T/nix-user-chroot" "$S")
NIX=$T/nix F=path:$T/cuda
t() { local step=$1; shift; local s=$SECONDS
  if timeout 1500 "$@" >"$o/$step.log" 2>&1; then st=ok; else st="fail($?)"; fi
  rec "$step" "$st" $((SECONDS - s)) "$(tail -1 "$o/$step.log" | cut -c1-90)"; }
for p in samples saxpy torch; do
  "${in[@]}" "$NIX" build --dry-run "$F#$p" >"$o/dry-$p.log" 2>&1
  rec "dry-$p" - - "$(grep -oE 'these [0-9]+ derivations? will be built' "$o/dry-$p.log" | grep -oE '[0-9]+' || echo 0) to build"
done
# cuda-samples 13 keeps deviceQuery under 1_Utilities/, not bin/ (the 2026-12-02 run called it by name and failed)
t deviceQuery "${in[@]}" sh -c "$NIX build --no-link --print-out-paths $F#samples | tail -1 | xargs -I{} {}/1_Utilities/deviceQuery/deviceQuery"
t saxpy       "${in[@]}" "$NIX" shell "$F#saxpy" -c saxpy
t torch-cuda  "${in[@]}" "$NIX" shell "$F#torch" -c python -c '
import time, torch
print("cuda", torch.version.cuda, "available", torch.cuda.is_available())
d = torch.device("cuda"); print("device", torch.cuda.get_device_name(0), torch.cuda.get_device_capability(0))
x = torch.randn(8192, 8192, device=d); torch.cuda.synchronize(); t = time.time()
for _ in range(20): y = x @ x
torch.cuda.synchronize(); s = time.time() - t
print(f"matmul 8192^2 x20: {s:.2f}s, {20 * 2 * 8192**3 / s / 1e12:.1f} TFLOP/s")'
rec store-size - - "$(du -sh "$S" | cut -f1)"
touch "$o/DONE"
