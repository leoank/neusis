#!/usr/bin/env bash
# EXP-20261207-spatnj: record the state of saarthi's signed copy on rogue.
# Usage (from the repo root, on rogue, as ank): run.sh before|after
# Writes notes/runs/RUN-20261207-sphh8y/<label>.txt. Read-only: changes nothing.
set -u
label=${1:?before or after}
here=notes/runs/RUN-20261207-sphh8y
dir="$HOME/Library/Application Support/neusis/signed/dev.leoank.saarthi"
copy="$dir/saarthi"
{
  echo "label: $label"
  echo "date: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  echo "home generation: $(readlink "$HOME/.local/state/nix/profiles/home-manager" 2>/dev/null)"
  echo "saarthi on PATH: $(command -v saarthi) -> $(readlink -f "$(command -v saarthi)")"
  echo "stamp: $(cat "$copy.source" 2>/dev/null || echo none)"
  echo "copy: $(ls -l "$copy" 2>&1)"
  echo "--- designated requirement"
  codesign -d -r- "$copy" 2>&1 | grep -E '^designated|Executable'
  echo "--- signature"
  codesign -dv "$copy" 2>&1 | grep -E '^(Identifier|Signature|TeamIdentifier|CDHash)'
  codesign --verify --strict "$copy" 2>&1 && echo "verify: ok"
  echo "--- node process"
  pid=$(launchctl list | awk '$3 == "org.nix-community.home.saarthi-node" { print $1 }')
  echo "pid: ${pid:-none}"
  [ -n "${pid:-}" ] && [ "$pid" != "-" ] && ps -o lstart=,comm= -p "$pid"
  echo "--- node version"
  "$copy" --version 2>&1 | head -1
  echo "--- sign agent log (tail)"
  tail -5 "$HOME/Library/Logs/saarthi-sign.log" 2>&1
} > "$here/$label.txt"
cat "$here/$label.txt"
