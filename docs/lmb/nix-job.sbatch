#!/usr/bin/env bash
# A SLURM job that runs a command in a flake's dev shell (docs/lmb/compute.md). Submit from
# hex, hal or max:   FLAKE=path:/cephfs/$USER/my-project sbatch nix-job.sbatch ./run-analysis
# The store lives in the job's $SLURM_TMPDIR and starts empty; substitutes come from the lab's
# cache on /flash first (ADR-0025, ADR-0027). At the end the shell's closure is pushed there, so
# the next job fetches it from /flash instead of the public caches.
#SBATCH -p cpu -n 1 -c 8 --mem=16G -t 2:00:00 -J nix-job
set -euo pipefail
FLAKE=${FLAKE:?set FLAKE to the flake to enter}
T=/cephfs/kumar/nix-tools S=$SLURM_TMPDIR/nix
LMB_CACHE=/net/flash/flash/kumar/nix-cache LMB_KEY=$HOME/.config/nix/lmb-cache-1
mkdir -p "$S/.cache"
export XDG_CACHE_HOME=$S/.cache NIX_USER_CONF_FILES=$S/.nix.conf
export NIX_SSL_CERT_FILE=/etc/pki/tls/certs/ca-bundle.crt   # static nix looks at Debian's path
export NIX_CONFIG="experimental-features = nix-command flakes
sandbox = true
sandbox-fallback = false
max-jobs = auto
store = local
substituters = file://$LMB_CACHE https://cache.nixos.org https://cache.nixos-cuda.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M= $(cat "$LMB_KEY.pub")"
nix() { "$T/nix-user-chroot" "$S" "$T/nix" "$@"; }
push_closure() {
  nix copy --to "file://$LMB_CACHE?compression=zstd&secret-key=$LMB_KEY.sec" "$@" &&
    nix path-info -r "$@" | cut -c12-43 | sed "s|.*|$LMB_CACHE/&.narinfo|" | xargs -r touch
}
# --profile keeps the shell's inputs as one store path, the thing worth pushing
nix develop --profile "$S/dev" "$FLAKE" -c "$@"
push_closure "$(nix path-info "$S/dev")"
