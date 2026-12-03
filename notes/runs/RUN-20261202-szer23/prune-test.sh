#!/usr/bin/env bash
# Runs ON a spark (copied there by run.sh), as kumar: EXP-20261202-szdwjv.
#   prune-test.sh stage            build lab/, push every closure, set ages, damage, plant NARs
#   prune-test.sh prune [--apply]  the prune script, --older-than 7
#   prune-test.sh verify           nix store verify --all on the cache, and its file counts
#   prune-test.sh fetch <attr>     fetch from the cache + cache.nixos.org; where each path came from
#   prune-test.sh clean            remove the scratch cache
set -uo pipefail
shopt -s nullglob
here=$(cd "$(dirname "$0")" && pwd)
E=/ssd/kumar/proot-exp R=/ssd/kumar/proot-exp/store-termux
C=/cephfs2/kumar/nix-cache-prunetest K=$HOME/.config/nix/lmb-cache-1
F=path:$here/lab#packages.aarch64-linux
mkdir -p "$R/store" "$R/var/nix" "$R/cache" "$R/etc"
export XDG_CACHE_HOME=$R/cache NIX_USER_CONF_FILES=$R/etc/nix.conf PROOT_TMP_DIR=$R
export NIX_CONFIG="experimental-features = nix-command flakes
sandbox = false
max-jobs = auto
store = local
substituters = file://$C https://cache.nixos.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= $(cat "$K.pub")"
px=("$E/bin/termux/bin/proot" -b "$R:/nix") NIX=$E/bin/nix
id=$(hostname -s); out=$here/out; mkdir -p "$out"; tsv=$out/$id.tsv
rec() { printf '%s\t%s\t%s\t%s\n' "$id" "$@" | tee -a "$tsv"; }
hp() { basename "$1" | cut -c1-32; }
age() { # age <days> <store path>...: the narinfo and its NAR
  local d=$1; shift
  for p in "$@"; do local n=$C/$(hp "$p").narinfo
    touch -d "$d days ago" "$n" "$C/$(sed -n 's/^URL: //p' "$n")"; done; }
path() { "${px[@]}" "$NIX" path-info "$F.$1" 2>/dev/null; }

case ${1:?mode} in
  stage)
    rm -rf "$C"; mkdir -p "$C"
    for a in hello-lab dep top dep2 top2 big1 big2; do
      "${px[@]}" "$NIX" build --no-link "$F.$a" >"$out/build-$a.log" 2>&1 || { rec "build-$a" fail -; exit 1; }
      "${px[@]}" "$NIX" copy --to "file://$C?compression=zstd&secret-key=$K.sec" "$(path $a)" >"$out/push-$a.log" 2>&1 \
        && rec "push-$a" ok "closure $("${px[@]}" "$NIX" path-info -r "$(path $a)" | wc -l)" || rec "push-$a" fail -
    done
    hl=$(path hello-lab)
    age 30 $("${px[@]}" "$NIX" path-info -r "$hl"); age 2 "$hl"
    age 30 "$(path dep)" "$(path top)" "$(path big1)"
    age 2 "$(path dep2)" "$(path top2)" "$(path big2)"
    rm -f "$C/$(hp "$(path dep2)").narinfo"
    b1=$C/$(sed -n 's/^URL: //p' "$C/$(hp "$(path big1)").narinfo")
    cp "$b1" "$C/nar/planted-old.nar.zst"; touch -d "30 days ago" "$C/nar/planted-old.nar.zst"
    cp "$b1" "$C/nar/planted-young.nar.zst"
    for a in hello-lab dep top dep2 top2 big1 big2; do echo "$a $(path $a)"; done >"$out/paths.txt"
    rec staged - "$(ls "$C"/*.narinfo | wc -l) narinfos, $(ls "$C"/nar | wc -l) NARs"
    ;;
  prune) shift
    l=$out/prune${1:+-apply}-$(date +%s%N).log
    python3 "$here/nix-file-cache-prune.py" "$C" --older-than 7 "$@" >"$l" 2>&1; st=$?
    rec "prune${1:+ $1}" "$st" "$(head -2 "$l" | tr '\n' ' ')"
    sed -n 's/^  - /deleted: /p' "$l" | while read -r x; do rec "  ${1:-dry}" - "$x"; done ;;
  verify)
    "${px[@]}" "$NIX" store verify --store "file://$C" --all >"$out/verify.log" 2>&1; rec verify "$?" "$(tail -1 "$out/verify.log" | cut -c1-80)"
    rec files - "$(ls "$C"/*.narinfo | wc -l) narinfos, $(ls "$C"/nar | wc -l) NARs: $(ls "$C"/nar | grep planted | tr '\n' ' ')" ;;
  fetch) a=${2:?attr}
    "${px[@]}" "$NIX" build -L --no-link --print-out-paths "$F.$a" >"$out/fetch-$a.log" 2>&1; st=$?
    l=$out/fetch-$a.log
    rec "fetch-$a" "$st" "ceph $(grep -c "from 'file://" "$l"), upstream $(grep -c "from 'https://" "$l"), built $(grep -c "^building '" "$l")" ;;
  clean) rm -rf "$C"; rec clean - "$C removed" ;;
esac
