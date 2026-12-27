#!/usr/bin/env bash
# All songs of a folder, looked up at three catalogues. Usage: isrc.sh MUSIC-FOLDER OUT-FOLDER   Reads the songs only.
set -euo pipefail
here=$(dirname "$0")
python3 "$here/dump.py" "$1" "$2/songs.json"
for source in deezer musicbrainz itunes; do
  python3 "$here/isrc.py" "$source" "$2/songs.json" "$2/$source.json" > "$2/$source.log" &
done
wait
cat "$2"/{deezer,musicbrainz,itunes}.log
