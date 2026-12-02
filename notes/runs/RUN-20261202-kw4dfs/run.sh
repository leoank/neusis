#!/usr/bin/env bash
# EXP-20261202-kw4ca5: what deletes home agenix secrets from rogue's $TMPDIR, and on what rule.
# Run on rogue as ank, from the repo root. Never reads a secret's contents: names and stat only.
#   notes/runs/RUN-20261202-kw4dfs/run.sh plant   # day 0: inventory + canaries with backdated atimes
#   notes/runs/RUN-20261202-kw4dfs/run.sh check   # a later day: inventory again + which canaries survived
set -uo pipefail
# BSD tools by path: nix puts GNU coreutils (stat, date, touch) first on PATH on rogue
mode=${1:-plant}
out=${YAJNA_RUN_DIR:-$(dirname "$0")}
T=$(getconf DARWIN_USER_TEMP_DIR)
C="${T}neusis-tmpclean-canary"
f="$out/$mode-$(date +%Y%m%d-%H%M).txt"
exec > >(tee "$f") 2>&1
sec() { printf '\n### %s\n' "$*"; }
st() { /usr/bin/stat -f '%N  birth=%SB  atime=%Sa  mtime=%Sm  ctime=%Sc' -t '%F %T' "$@"; }

sec "host and temp dir"
date; sw_vers | tr '\n' ' '; echo; echo "DARWIN_USER_TEMP_DIR=$T"
mount | grep -E ' on / ' ; diskutil info / | grep -iE 'File System Personality|noatime' || true

sec "expected home secrets (what the agent decrypted on its last run, from its log)"
log=~/Library/Logs/agenix/stdout
last=$(grep -oE "agenix\.d/[0-9]+/" "$log" | tail -1)
expected=$(grep -F "$last" "$log" | grep -oE "agenix\.d/[0-9]+/[A-Za-z0-9_.-]+'" | sed -E "s|.*/||; s|'$||" | sort -u)
echo "last generation in the log: $last ($(echo "$expected" | wc -w | tr -d ' ') secrets)"
echo "$expected" | tr '\n' ' '; echo
echo "decryption runs in the log:"; grep -oE "agenix\.d/[0-9]+/" "$log" | uniq -c
sec "generations in agenix.d and the current link"
ls -la "${T}agenix" "${T}agenix.d" 2>&1
sec "files in the current generation (stat only)"
for g in "${T}agenix.d"/*; do echo "== $g"; for x in "$g"/*; do [ -e "$x" ] && st "$x"; done; done
sec "expected but missing in the current generation"
cur=$(readlink "${T}agenix")
for n in $expected; do [ -e "$cur/$n" ] || echo "missing: $n"; done

sec "the macOS cleaner: dirhelper job and its recent activity"
for p in /System/Library/LaunchDaemons/com.apple.bsd.dirhelper.plist; do [ -f "$p" ] && plutil -p "$p"; done
launchctl print system/com.apple.bsd.dirhelper 2>/dev/null | grep -E 'state|runs|last exit|run interval|StartCalendarInterval' | head
log show --last 7d --style compact --predicate 'process == "dirhelper" OR eventMessage CONTAINS[c] "dirhelper"' 2>/dev/null | tail -20
sec "periodic temp cleanup settings (they cover /tmp, listed for comparison)"
grep -hE 'clean_tmps|daily_clean_tmps' /etc/defaults/periodic.conf /etc/periodic.conf* 2>/dev/null | head

case $mode in
  plant)
    sec "planting canaries in $C"
    rm -rf "$C"; mkdir -p "$C"
    for d in 0 2 4 7 10; do
      echo canary >"$C/atime-${d}d"
      /usr/bin/touch -a -t "$(/bin/date -v-${d}d +%Y%m%d%H%M)" "$C/atime-${d}d"
      echo canary >"$C/mtime-${d}d"
      /usr/bin/touch -t "$(/bin/date -v-${d}d +%Y%m%d%H%M)" "$C/mtime-${d}d"
    done
    mkdir -p "$C/agenix.d/1"; echo canary >"$C/agenix.d/1/s"; /usr/bin/touch -t "$(/bin/date -v-10d +%Y%m%d%H%M)" "$C/agenix.d/1/s"
    for x in "$C"/* "$C/agenix.d/1/s"; do [ -f "$x" ] && st "$x"; done
    ;;
  check)
    sec "canaries left in $C"
    for x in "$C"/* "$C/agenix.d/1/s"; do [ -f "$x" ] && st "$x"; done
    for d in 0 2 4 7 10; do for k in atime mtime; do [ -e "$C/$k-${d}d" ] || echo "gone: $k-${d}d"; done; done
    [ -e "$C/agenix.d/1/s" ] || echo "gone: agenix.d/1/s"
    ;;
esac
echo; echo "written: $f"
