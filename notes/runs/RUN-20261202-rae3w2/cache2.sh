#!/usr/bin/env bash
# Runs ON a spark (nix in proot-termux over /ssd) or IN a SLURM job (nix-user-chroot over the
# job's $SLURM_TMPDIR), as kumar: EXP-20261202-rabxdn. Copied next to lab/ by run.sh.
#   cache2.sh key                 make the signing key in ~/.config/nix (shared home), once
#   cache2.sh wipe                empty the scratch cache
#   cache2.sh build <attr>...     build from source, substituting only from cache.nixos.org
#   cache2.sh push <attr>...      push the closure paths cache.nixos.org lacks, signed (H1)
#   cache2.sh sync-push <epoch> <attr>...   the same, starting at that second (H2)
#   cache2.sh fetch <attr>        get it with the Ceph cache + cache.nixos.org; where each path came from
#   cache2.sh verify              nix store verify --all on the cache, and its file counts (H2, H3)
#   cache2.sh prune <attr>        delete that path's narinfo, then sweep NARs no narinfo names (H3)
#   cache2.sh missing <dir>       a nix command with file://<dir> as a substituter (H5)
# Appends to out/<host>.tsv beside this script.
set -uo pipefail
shopt -s nullglob   # an empty cache: globs expand to nothing (attempt 1 counted a literal *)
here=$(cd "$(dirname "$0")" && pwd)
F=path:$here/lab
C=${CACHE:-/cephfs/kumar/nix-cache-exp}
K=$HOME/.config/nix/lmb-cache-1
sys=$(uname -m)-linux
if [ -n "${SLURM_JOB_ID:-}" ]; then           # cluster node: nix-user-chroot, sandbox on
  T=/cephfs/$USER/nix-tools S=$SLURM_TMPDIR/nix-root
  mkdir -p "$S/.cache"; NIX=$T/nix; px=("$T/nix-user-chroot" "$S")
  export XDG_CACHE_HOME=$S/.cache NIX_USER_CONF_FILES=$S/.nix.conf
  export NIX_SSL_CERT_FILE=/etc/pki/tls/certs/ca-bundle.crt
  SB=$'sandbox = true\nsandbox-fallback = false'
else                                          # spark: proot-termux, no sandbox
  E=/ssd/kumar/proot-exp R=/ssd/kumar/proot-exp/store-termux
  mkdir -p "$R/store" "$R/var/nix" "$R/cache" "$R/etc"
  NIX=$E/bin/nix px=("$E/bin/termux/bin/proot" -b "$R:/nix")
  export XDG_CACHE_HOME=$R/cache NIX_USER_CONF_FILES=$R/etc/nix.conf PROOT_TMP_DIR=$R
  SB='sandbox = false'
fi
id=$(hostname -s)${SLURM_JOB_ID:+-$SLURM_JOB_ID}
out=$here/out; mkdir -p "$out"; tsv=$out/$id.tsv
rec() { printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$@" | tee -a "$tsv"; }
conf() { export NIX_CONFIG="experimental-features = nix-command flakes
$SB
max-jobs = auto
store = local
substituters = $1
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= $(cat "$K.pub" 2>/dev/null)"; }
conf "file://$C https://cache.nixos.org"
nix_() { "${px[@]}" "$NIX" "$@"; }
t() { local step=$1; shift; local s=$SECONDS
  if timeout 1800 "$@" >"$out/$id.$step.log" 2>&1; then st=ok; else st="fail($?)"; fi
  rec "$step" "$st" $((SECONDS - s)) "$(tail -1 "$out/$id.$step.log" | cut -c1-100)"; }
outpath() { nix_ path-info "$F#packages.$sys.$1" 2>/dev/null; }

push() { # push <attr>: only the closure paths cache.nixos.org does not have
  local a=$1 p all up miss s=$SECONDS
  p=$(outpath "$a") || { rec "push-$a" "fail(not built)" - -; return; }
  all=$(nix_ path-info -r "$p")
  # one query per path: a batch fails whole when any path is missing (attempt 2 saw "upstream has 0")
  up=$(for q in $all; do nix_ path-info --store https://cache.nixos.org "$q" 2>/dev/null; done)
  miss=$(comm -23 <(tr ' ' '\n' <<<"$all" | sort) <(sort <<<"$up"))
  echo "$miss" >"$out/$id.push-$a.paths"
  if nix_ copy --no-recursive --to "file://$C?compression=zstd&secret-key=$K.sec" $miss \
       >"$out/$id.push-$a.log" 2>&1; then st=ok; else st="fail($?)"; fi
  rec "push-$a" "$st" $((SECONDS - s)) "closure $(wc -w <<<"$all"), upstream has $(wc -w <<<"$up"), pushed $(wc -w <<<"$miss"): $(tail -1 "$out/$id.push-$a.log" | cut -c1-60)"
}

case ${1:?mode} in
  key)
    if [ -f "$K.sec" ]; then rec key exists - "$(cat "$K.pub")"; else
      mkdir -p "$(dirname "$K")"; (umask 077; "$NIX" key generate-secret --key-name lmb-cache-1 >"$K.sec")
      "$NIX" key convert-secret-to-public <"$K.sec" >"$K.pub"; rec key made - "$(cat "$K.pub")"; fi
    ls -l "$K.sec" | cut -c1-10 >>"$out/$id.key-mode" ;;
  wipe) rm -rf "$C"; mkdir -p "$C"; rec wipe ok - "$C" ;;
  build) shift; conf https://cache.nixos.org
    for a in "$@"; do t "build-$a" "${px[@]}" "$NIX" build --no-link --print-out-paths "$F#packages.$sys.$a"; done ;;
  push) shift; for a in "$@"; do push "$a"; done ;;
  sync-push) shift; at=$1; shift
    while [ "$(date +%s)" -lt "$at" ]; do sleep 0.1; done
    rec sync-start - - "$(date +%s.%N)"
    for a in "$@"; do push "$a"; done ;;
  fetch) a=${2:?attr}
    nix_ build --dry-run "$F#packages.$sys.$a" >"$out/$id.dry-$a.log" 2>&1
    rec "dry-$a" - - "$(grep -oE '(these [0-9]+|this) (derivations?|paths?) will be (built|fetched)[^:]*' "$out/$id.dry-$a.log" | tr '\n' ';')"
    t "fetch-$a" "${px[@]}" "$NIX" build -L --no-link --print-out-paths "$F#packages.$sys.$a"
    l=$out/$id.fetch-$a.log
    rec "from-$a" - - "ceph $(grep -c "from 'file://" "$l"), upstream $(grep -c "from 'https://" "$l"), built $(grep -cE "^building '|: building " "$l")"
    p=$(grep -E '^/nix/store/' "$l" | tail -1)
    [ -n "$p" ] && t "sigs-$a" "${px[@]}" "$NIX" path-info --sigs "$p" ;;
  verify)
    t verify "${px[@]}" "$NIX" store verify --store "file://$C" --all
    n=$(ls "$C"/*.narinfo 2>/dev/null | wc -l); m=$(ls "$C"/nar 2>/dev/null | wc -l)
    named=$(cat "$C"/*.narinfo 2>/dev/null | grep -c '^URL:')
    rec files - - "$n narinfo, $m NAR files, $named NARs named; $(du -sh "$C" | cut -f1)" ;;
  prune) a=${2:?attr}; p=$(outpath "$a") || { rec "prune-$a" "fail(not built)" - -; exit 1; }; h=$(basename "$p" | cut -c1-32)
    rm -f "$C/$h.narinfo"; rec "prune-$a" ok - "deleted $h.narinfo"
    keep=$(sed -n 's#^URL: ##p' "$C"/*.narinfo | sort)
    gone=0; for f in "$C"/nar/*; do grep -qxF "nar/$(basename "$f")" <<<"$keep" || { rm -f "$f"; gone=$((gone+1)); }; done
    rec sweep ok - "removed $gone NAR files no narinfo names" ;;
  missing) d=${2:?dir}; conf "file://$d https://cache.nixos.org"
    t "missing-$(basename "$d")" "${px[@]}" "$NIX" build --dry-run "$F#packages.$sys.hello-lab"
    rec "missing-dir-$(basename "$d")" - - "$(grep -iE 'warn|error' "$out/$id.missing-$(basename "$d").log" | head -2 | tr '\n' ' ' | cut -c1-120); dir now $([ -e "$d" ] && echo EXISTS || echo absent)" ;;
esac
