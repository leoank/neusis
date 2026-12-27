#!/usr/bin/env bash
# What macOS says of files in the Google Drive app's folder: uploaded or not, at what cost.
# Prints counts and times, no names.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
folder=${1:-$(echo "$HOME"/Library/CloudStorage/GoogleDrive-*/"My Drive"/photography)}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
/usr/bin/find "$folder" -type f ! -name '.*' >"$tmp/list"
blocks() { tr '\n' '\0' <"$tmp/list" | xargs -0 /usr/bin/stat -f '%b' | awk '{b+=$1; if ($1 == 0) z++} END {print b+0 " blocks, " z+0 " files with none"}'; }
now() { /usr/bin/perl -MTime::HiRes=time -e 'printf "%.2f", time'; }
echo "files: $(wc -l <"$tmp/list" | tr -d ' ')"
echo "on the disk before: $(blocks)"
t=$(now)
awk 'NR % 140 == 1' "$tmp/list" | head -50 >"$tmp/some"
while IFS= read -r f; do /usr/bin/fileproviderctl evaluate "$f" 2>/dev/null | grep -o 'isUploaded = [01]' | head -1; done <"$tmp/some" | sort | uniq -c
echo "fileproviderctl: $(echo "($(now) - $t) * 1000 / $(wc -l <"$tmp/some")" | bc) ms a file"
t=$(now)
/usr/bin/osascript -l JavaScript "$here/uploaded.js" "$tmp/list"
echo "JavaScript, all: $(echo "$(now) - $t" | bc) s"
head -1 "$here/ask.sh" >"$tmp/plain"; echo "$tmp/plain" >"$tmp/one"
echo "a file outside Drive: $(/usr/bin/osascript -l JavaScript "$here/uploaded.js" "$tmp/one")"
echo "on the disk after: $(blocks)"
