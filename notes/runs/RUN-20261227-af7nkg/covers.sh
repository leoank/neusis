#!/usr/bin/env bash
# The size of the cover iTunes gives for the first song it finds: covers.sh [FOLDER]
set -euo pipefail
for f in "${1:-$HOME/Music}"/*.flac; do
  tag() { metaflac --show-tag="$1" "$f" | head -1 | cut -d= -f2-; }
  url=$(curl -sG --max-time 15 https://itunes.apple.com/search --data-urlencode "term=$(tag TITLE) $(tag ALBUM)" -d country=IN -d entity=song -d limit=1 | jq -r '.results[0].artworkUrl100')
  echo "$(basename "$f"): $(curl -s --max-time 20 "${url/100x100bb/1400x1400bb}" | file - | grep -oE '[0-9]{3,4} ?x ?[0-9]{3,4}' | tail -1)"
done
