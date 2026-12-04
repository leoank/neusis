#!/usr/bin/env bash
# Runs ON a spark as kumar (EXP-20261204-eh53pk); run.sh copies it to /ssd/kumar/flash-exp/.
#   fc.sh push  <name> <cache> <store path>   nix copy the closure into file://<cache>, signed
#   fc.sh fetch <name> <cache> <store path>   nix copy it from the cache into an empty store
#   fc.sh meta  <name> <cache> <store path>   list the closure's narinfos through the cache
#   fc.sh write <name> <dir>                  1 GiB written with fdatasync, 5000 small files
#   fc.sh read  <name> <dir>                  read the 1 GiB file (written on another host)
# Prints "RESULT<TAB>host<TAB>step<TAB>name<TAB>seconds<TAB>detail" lines.
# Every nix call gets a fresh XDG_CACHE_HOME: nix remembers which paths a cache has, and a
# remembered answer from an earlier repetition would skip a push or a lookup.
set -uo pipefail
E=/ssd/$USER/proot-exp W=/ssd/$USER/flash-exp
K=$HOME/.config/nix/lmb-cache-1
host=$(hostname -s)
now() { date +%s.%N; }
res() { printf 'RESULT\t%s\t%s\t%s\t%s\t%s\n' "$host" "$1" "$2" "$3" "$4"; }
nixin() { # nixin <store root> args...: nix inside proot with <root> as /nix
  local r=$1; shift
  mkdir -p "$r/store" "$r/var/nix" "$r/etc"
  local c; c=$(mktemp -d "$W/xdg.XXXX")
  XDG_CACHE_HOME=$c NIX_USER_CONF_FILES=$r/etc/nix.conf PROOT_TMP_DIR=$W \
  NIX_CONFIG="experimental-features = nix-command flakes
sandbox = false
store = local
substituters =
trusted-public-keys = $(cat "$K.pub")" \
    "$E/bin/termux/bin/proot" -b "$r:/nix" "$E/bin/nix" "$@"
  local rc=$?; rm -rf "$c"; return $rc
}
mode=${1:?mode}; name=${2:?name}
case $mode in
  push) C=$3 P=$4; mkdir -p "$C"
    s=$(now); nixin "$E/store-termux" copy --to "file://$C?compression=zstd&secret-key=$K.sec" "$P" >"$W/push-$name.log" 2>&1; rc=$?; e=$(now)
    res push "$name" "$(echo "$e - $s" | bc)" "rc=$rc $(du -sm "$C" | cut -f1) MB $(ls "$C" | wc -l) entries $(tail -1 "$W/push-$name.log" | cut -c1-80)" ;;
  fetch) C=$3 P=$4; F=$W/fetch-root; chmod -R u+w "$F" 2>/dev/null; rm -rf "$F"
    s=$(now); nixin "$F" copy --from "file://$C" "$P" >"$W/fetch-$name.log" 2>&1; rc=$?; e=$(now)
    n=$(nixin "$F" path-info -r "$P" 2>/dev/null | wc -l)
    res fetch "$name" "$(echo "$e - $s" | bc)" "rc=$rc $n paths, $(du -sm "$F/store" | cut -f1) MB unpacked $(tail -1 "$W/fetch-$name.log" | cut -c1-80)"
    chmod -R u+w "$F"; rm -rf "$F" ;;
  meta) C=$3 P=$4
    s=$(now); n=$(nixin "$W/meta-root" path-info --store "file://$C" -r "$P" 2>"$W/meta-$name.log" | wc -l); e=$(now)
    res meta "$name" "$(echo "$e - $s" | bc)" "$n paths"; rm -rf "$W/meta-root" ;;
  write) D=$3/fc-probe; rm -rf "$D"; mkdir -p "$D/small"
    dd if=/dev/zero of="$D/big" bs=1M count=1024 conv=fdatasync 2>"$W/dd-$name.log"
    res dd-write "$name" - "$(tail -1 "$W/dd-$name.log")"
    s=$(now); for i in $(seq 1 5000); do echo "$i" >"$D/small/f$i"; done; sync; e=$(now); res small-write "$name" "$(echo "$e - $s" | bc)" 5000
    s=$(now); cat "$D"/small/f* >/dev/null; e=$(now); res small-read "$name" "$(echo "$e - $s" | bc)" 5000
    s=$(now); rm -rf "$D/small"; e=$(now); res small-rm "$name" "$(echo "$e - $s" | bc)" 5000 ;;
  read) D=$3/fc-probe
    s=$(now); cat "$D/big" >/dev/null; e=$(now)
    res read "$name" "$(echo "$e - $s" | bc)" "$(echo "1073.741824 / ($e - $s)" | bc) MB/s"; rm -rf "$D" ;;
esac
