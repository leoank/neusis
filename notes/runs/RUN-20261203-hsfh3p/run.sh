#!/usr/bin/env bash
# RUN-20261203-hsfh3p: record the key events curiosity's built-in keyboard sends while
# someone presses, in order (EXP-20261203-hsfh03):
#   1. Esc, F1 … F12 without Fn, left to right (not the power key)
#   2. Esc, F1 … F12 with Fn held
#   3. Copilot, ⊞, alt gr, \| (left of Z), #~ (left of Enter), caps lock, prtsc
# It reads the keyboard (MKB0001) and the ACPI Video Bus (brightness keys) with evtest for
# $SECONDS_TO_RECORD seconds (default 150); needs the input group, not root. evtest comes from
# the flake's own nixpkgs. Outputs beside the script, or in $YAJNA_RUN_DIR.
set -euo pipefail
out=${YAJNA_RUN_DIR:-$(dirname "$0")}
secs=${SECONDS_TO_RECORD:-150}
kbd=/dev/input/by-path/platform-NVDA0200:02-event-kbd
video=/dev/input/$(awk 'BEGIN{RS=""} /Name="Video Bus"/' /proc/bus/input/devices | grep -o 'event[0-9]*')
evtest=$(nix build --no-link --print-out-paths --inputs-from . nixpkgs#evtest)/bin/evtest
for d in "$kbd" "$video"; do
  name=$(basename "$(readlink -f "$d")")
  timeout "$secs" "$evtest" "$d" > "$out/$name.log" 2>&1 &
done
echo "recording $secs s from $kbd and $video: press the keys now"
wait || true
# One line per key press, in order: time, device, scan code (MSC_SCAN) and key code
for f in "$out"/event*.log; do
  dev=$(basename "$f" .log)
  awk -v dev="$dev" '
    /MSC_SCAN/ { scan=$NF }
    /type 1 \(EV_KEY\).*value 1$/ { t=$3; sub(",","",t); code=$0; sub(/.*\(/,"",code); sub(/\).*/,"",code); print t, dev, scan, code; scan="-" }
  ' "$f"
done | sort -n > "$out/presses.tsv"
cat "$out/presses.tsv"
