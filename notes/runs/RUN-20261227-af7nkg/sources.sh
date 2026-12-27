#!/usr/bin/env bash
# What each source makes of the songs in a folder, on copies: sources.sh [FOLDER]
# It sends titles, artists and fingerprints to the sources.
set -uo pipefail
songs=${1:-$HOME/Music}
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
tag() { metaflac --show-tag="$1" "$2" | head -1 | cut -d= -f2-; }
echo "== as they are"
for f in "$songs"/*.flac; do
  echo "$(basename "$f") | album $(tag ALBUM "$f") | date $(tag DATE "$f") | cover $(metaflac --list --block-type=PICTURE "$f" | awk '/^  width/ {w=$2} END {print w ? w " px" : "none"}')"
done
try() {
  local name=$1 plugins=$2 d=$tmp/$1
  mkdir -p "$d/in" "$d/lib"
  cp "$songs"/*.flac "$d/in/"
  cat >"$d/config.yaml" <<C
directory: $d/lib
library: $d/db
plugins: $plugins
import: {quiet: yes, quiet_fallback: skip, copy: yes, write: yes, timid: no}
paths: {singleton: \$title}
C
  BEETSDIR=$d timeout 100 beet -vv import -s "$d/in" >"$d/log" 2>&1
  { echo "== $name"
    BEETSDIR=$d beet ls -f '  took: $title | $artist | album $album | $data_source'
    grep -aE 'Candidate:|Success\. Distance|Similarity|distance|chroma:|rror' "$d/log" | cut -c1-170 | sort | uniq -c | head -40
  } >"$d/out"
}
try musicbrainz "musicbrainz chroma" &
try deezer "deezer" &
wait
cat "$tmp"/{musicbrainz,deezer}/out
echo "== iTunes, India"
for f in "$songs"/*.flac; do
  curl -sG --max-time 15 https://itunes.apple.com/search --data-urlencode "term=$(tag TITLE "$f") $(tag ALBUM "$f")" -d country=IN -d entity=song -d limit=3 |
    jq -r --arg f "$(basename "$f")" '"  \($f): " + ([.results[] | "\(.trackName) | \(.artistName) | \(.collectionName) | \(.releaseDate[:4]) | track \(.trackNumber)"] | join("\n      ") | if . == "" then "nothing" else . end)'
done
