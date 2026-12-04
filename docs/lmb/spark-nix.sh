# Nix on a DGX Spark (lgspark*) without root: source this from bash, then use `nix …` as usual.
#   . /path/to/neusis/docs/lmb/spark-nix.sh
#   nix develop path:./my-flake -c python …
#   push_closure "$(nix path-info path:./my-flake#default)"   # share a result through the lab cache
# The store is the spark's /ssd, seen as /nix through proot-termux (docs/lmb/compute.md).
# Substitutes come from the lab's cache on /flash first, then the public caches (ADR-0025, ADR-0027).
E=/ssd/$USER/proot-exp R=/ssd/$USER/proot-exp/store-termux
LMB_CACHE=/net/flash/flash/kumar/nix-cache LMB_KEY=$HOME/.config/nix/lmb-cache-1
mkdir -p "$R/store" "$R/var/nix" "$R/cache" "$R/etc"   # without these nix silently uses ~/.local/share
export XDG_CACHE_HOME=$R/cache NIX_USER_CONF_FILES=$R/etc/nix.conf PROOT_TMP_DIR=$R
export NIX_CONFIG="experimental-features = nix-command flakes
sandbox = false
max-jobs = auto
store = local
substituters = file://$LMB_CACHE https://cache.nixos.org https://cache.nixos-cuda.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M= $(cat "$LMB_KEY.pub" 2>/dev/null)"
p() { "$E/bin/termux/bin/proot" -b "$R:/nix" "$@"; }   # run anything with /nix in view
nix() { p "$E/bin/nix" "$@"; }
# push_closure <store path>…: copy whole closures into the lab cache, signed, and mark every
# path of them as just used, so nix-file-cache-prune.py keeps them (a file cache must hold
# whole closures, EXP-20261202-rabxdn)
push_closure() {
  nix copy --to "file://$LMB_CACHE?compression=zstd&secret-key=$LMB_KEY.sec" "$@" &&
    nix path-info -r "$@" | cut -c12-43 | sed "s|.*|$LMB_CACHE/&.narinfo|" | xargs -r touch
}
