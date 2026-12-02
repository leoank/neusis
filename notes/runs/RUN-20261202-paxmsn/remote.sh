#!/usr/bin/env bash
# Runs ON a spark (copied there by run.sh), as kumar: EXP-20261202-paxkzz.
# 1. ptrace overhead: the same sources built with the host's gcc natively and inside proot-termux
#    (GNU hello: configure-heavy, many short processes; zstd: compile-heavy, make -j).
# 2. a nix build from source under proot: `--rebuild` of nixpkgs' zstd.
# 3. CUDA on the GB10 from cache.nixos-cuda.org: deviceQuery (cuda-samples), saxpy, PyTorch,
#    with the host's driver libraries bound at /run/opengl-driver/lib inside proot.
# Writes results.tsv and logs into $E/bench-out.
set -uo pipefail
E=/ssd/kumar/proot-exp
P=$E/bin/termux/bin/proot NIX=$E/bin/nix R=$E/store-termux
out=$E/bench-out; mkdir -p "$out"; tsv=$out/results.tsv
printf 'step\tstatus\tseconds\tdetail\n' >"$tsv"
rec() { printf '%s\t%s\t%s\t%s\n' "$@" | tee -a "$tsv"; }
export XDG_CACHE_HOME=$R/cache NIX_USER_CONF_FILES=$R/etc/nix.conf PROOT_TMP_DIR=$R
export NIX_CONFIG=$'experimental-features = nix-command flakes\nsandbox = false\nmax-jobs = auto\nstore = local\nextra-substituters = https://cache.nixos-cuda.org\nextra-trusted-public-keys = cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M='
mkdir -p "$R/store" "$R/var/nix" "$R/cache" "$R/etc"

# only the driver's libraries, not all of the host's /usr/lib, at the path nixpkgs' CUDA looks in
D=$E/driver; rm -rf "$D"; mkdir -p "$D"
for l in /usr/lib/aarch64-linux-gnu/libcuda.so* /usr/lib/aarch64-linux-gnu/libnvidia-*.so* \
         /usr/lib/aarch64-linux-gnu/libnvcuvid.so* /usr/lib/aarch64-linux-gnu/libnvoptix.so*; do
  [ -e "$l" ] && ln -sf "$l" "$D/"; done
proot=("$P" -b "$R:/nix" -b "$D:/run/opengl-driver/lib")
t() { # t <step> <cmd…>: time it, log it, record it
  local step=$1; shift; local s=$SECONDS
  if timeout 7200 "$@" >"$out/$step.log" 2>&1; then st=ok; else st="fail($?)"; fi
  rec "$step" "$st" $((SECONDS - s)) "$(tail -1 "$out/$step.log" | cut -c1-100)"
}

# --- 1. ptrace overhead with the host's own gcc
B=$E/bench; mkdir -p "$B"
[ -f "$B/hello.tgz" ] || curl -sfL -o "$B/hello.tgz" https://ftpmirror.gnu.org/hello/hello-2.12.1.tar.gz
[ -f "$B/zstd.tgz" ] || curl -sfL -o "$B/zstd.tgz" https://github.com/facebook/zstd/releases/download/v1.5.7/zstd-1.5.7.tar.gz
build_hello() { rm -rf "$B/h" && mkdir "$B/h" && tar -xzf "$B/hello.tgz" -C "$B/h" && cd "$B/h"/hello-* && ./configure -q && make -s -j20; }
build_zstd() { rm -rf "$B/z" && mkdir "$B/z" && tar -xzf "$B/zstd.tgz" -C "$B/z" && cd "$B/z"/zstd-* && make -s -j20 lib-release zstd-release; }
export -f build_hello build_zstd; export B
t native-hello  bash -c build_hello
t proot-hello   "${proot[@]}" bash -c build_hello
t native-zstd   bash -c build_zstd
t proot-zstd    "${proot[@]}" bash -c build_zstd

# --- 2. a nix build from source under proot
NP=github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010
t nix-zstd-fetch   "${proot[@]}" "$NIX" build --no-link "$NP#zstd"
t nix-zstd-rebuild "${proot[@]}" "$NIX" build --no-link --rebuild "$NP#zstd"

# --- 3. CUDA from cache.nixos-cuda.org
F=path:$E/cuda
for p in samples saxpy torch; do
  "${proot[@]}" "$NIX" build --dry-run "$F#$p" >"$out/dry-$p.log" 2>&1
  nb=$(grep -oE 'these [0-9]+ derivations? will be built' "$out/dry-$p.log" | grep -oE '[0-9]+' || echo 0)
  nf=$(grep -oE 'these [0-9]+ paths? will be fetched \([^)]*\)' "$out/dry-$p.log" | head -1 || true)
  rec "dry-$p" - - "${nb:-0} to build; ${nf:-nothing to fetch}"
done
nvidia-smi --query-gpu=name,driver_version,compute_cap --format=csv,noheader >"$out/nvidia-smi.txt" 2>&1
t cuda-samples-fetch "${proot[@]}" "$NIX" build --no-link "$F#samples"
t deviceQuery        "${proot[@]}" "$NIX" shell "$F#samples" -c deviceQuery
t saxpy              "${proot[@]}" "$NIX" shell "$F#saxpy" -c saxpy
t torch-fetch        "${proot[@]}" "$NIX" build --no-link "$F#torch"
t torch-cuda         "${proot[@]}" "$NIX" shell "$F#torch" -c python -c '
import time, torch
print("cuda", torch.version.cuda, "available", torch.cuda.is_available())
d = torch.device("cuda"); print("device", torch.cuda.get_device_name(0), torch.cuda.get_device_capability(0))
x = torch.randn(8192, 8192, device=d); torch.cuda.synchronize(); t = time.time()
for _ in range(20): y = x @ x
torch.cuda.synchronize(); s = time.time() - t
print(f"matmul 8192^2 x20: {s:.2f}s, {20 * 2 * 8192**3 / s / 1e12:.1f} TFLOP/s")'
du -sh "$R/store" | sed 's/^/store size: /' >>"$out/summary.txt"
touch "$out/DONE"
