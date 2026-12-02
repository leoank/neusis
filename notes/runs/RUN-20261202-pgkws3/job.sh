#!/usr/bin/env bash
# Runs IN a SLURM job on a cluster node (EXP-20261202-pfp5z8, second run): Nix with a store on the
# node's local /ssd, entered with nix-user-chroot (a user namespace binds it to /nix: a real
# /nix/store, no ptrace), the build sandbox on. Tools and flakes come from Ceph ($T).
set -uo pipefail
T=/cephfs/$USER/nix-tools
# node-local store: on the nodes /ssd is root's and each job gets its own /ssd/<user>-<jobid>
# (SLURM_TMPDIR), gone after the job, so every job starts from an empty store
S=${SLURM_TMPDIR:-${TMPDIR:-/tmp}}/nix-root
o=$T/out-${SLURM_JOB_ID:-manual}; mkdir -p "$o"; tsv=$o/results.tsv
printf 'step\tstatus\tseconds\tdetail\n' >"$tsv"
rec() { printf '%s\t%s\t%s\t%s\n' "$@" | tee -a "$tsv"; }
echo "node $(hostname -s), job ${SLURM_JOB_ID:-}, cpus ${SLURM_CPUS_ON_NODE:-?}" >"$o/node.txt"
mkdir -p "$S" "$S/.cache" || { echo "cannot create $S" >&2; exit 1; }
export XDG_CACHE_HOME=$S/.cache NIX_USER_CONF_FILES=$S/.nix.conf
# static nix looks for CAs at Debian's path; AlmaLinux keeps them under /etc/pki
for c in /etc/ssl/certs/ca-certificates.crt /etc/pki/tls/certs/ca-bundle.crt; do
  [ -r "$c" ] && { export NIX_SSL_CERT_FILE=$c; break; }; done
export NIX_CONFIG=$'experimental-features = nix-command flakes\nsandbox = true\nsandbox-fallback = false\nmax-jobs = auto\nstore = local'  # no silent unsandboxed build
in=("$T/nix-user-chroot" "$S")
NIX=$T/nix NP=github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010
t() { local step=$1; shift; local s=$SECONDS
  if timeout 1500 "$@" >"$o/$step.log" 2>&1; then st=ok; else st="fail($?)"; fi
  rec "$step" "$st" $((SECONDS - s)) "$(tail -1 "$o/$step.log" | cut -c1-90)"; }
t nix-root   "${in[@]}" sh -c 'ls -ld /nix && id -un && touch /nix/.w && rm /nix/.w && echo "/nix is ours"'
t sandbox    "${in[@]}" "$NIX" config show sandbox
t hello      "${in[@]}" "$NIX" shell "$NP#hello" -c hello
t pydev      "${in[@]}" "$NIX" develop "path:$T/pydev" -c python -c 'import numpy, scipy, pandas, matplotlib; print("numpy", numpy.__version__)'
t rebuild    "${in[@]}" "$NIX" build --no-link --rebuild "$NP#hello"
grep -m1 -oE 'sandbox[^ ]*' "$o/rebuild.log" >/dev/null; rec store-size - - "$(du -sh "$S" | cut -f1)"
touch "$o/DONE"
