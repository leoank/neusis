#!/usr/bin/env bash
# Move the flake inputs that `nix flake update` can't: the ones whose URL names a release
# branch (nixos-26.05, release-26.05, …) or a version tag (v0.14.0). ADR-0037.
#
#   move-pins.sh releases|tags          print what would move, nothing if all is current
#   move-pins.sh releases|tags --write  move it: the URLs in modules/, fleet/ and examples/ (and the CLI's defaults,
#                                       for releases), flake.nix and flake.lock
#
# A release counts once nixpkgs has its plain tag (26.11; the betas are 26.11-beta) and every
# release-pinned input has the matching branch. Until then nothing moves.
set -euo pipefail

usage() { echo "usage: move-pins.sh releases|tags [--write]" >&2; exit 2; }
[ $# -ge 1 ] || usage
kind=$1
write=${2:-}
cd "$(git rev-parse --show-toplevel)"

files() { git ls-files 'modules/*.nix' 'fleet/*.nix' 'examples/*.nix' ':!*.test.nix' cli/internal/wizard/wizard.go; }
# Every pinned flake URL in those files: github:owner/repo/<ref matching $1>
pins() { files | xargs grep -hoE "\"github:[^/\"]+/[^/\"]+/$1\"" | tr -d '"' | sort -u; }
refs() { git ls-remote "$1" "https://github.com/$2" | sed 's|.*refs/[a-z]*/||'; }

declare -A new=()
case $kind in
releases)
  latest=$(refs --tags NixOS/nixpkgs | grep -xE '[0-9]{2}\.(05|11)' | sort -V | tail -1)
  while read -r url; do
    IFS=/ read -r owner repo ref <<<"${url#github:}"
    want=${ref%-*}-$latest
    [ "$ref" != "$want" ] || continue
    # not grep -q: it leaves at the match, which under pipefail can fail what feeds it
    if ! refs --heads "$owner/$repo" | grep -xF "$want" >/dev/null; then
      echo "waiting: $owner/$repo has no $want yet" >&2
      exit 0
    fi
    new[$url]=github:$owner/$repo/$want
  done < <(pins '[a-z-]+-[0-9]{2}\.[0-9]{2}')
  ;;
tags)
  while read -r url; do
    IFS=/ read -r owner repo ref <<<"${url#github:}"
    want=$(refs --tags "$owner/$repo" | grep -xE 'v[0-9]+(\.[0-9]+)+' | sort -V | tail -1)
    [ "$ref" = "$want" ] || new[$url]=github:$owner/$repo/$want
  done < <(pins 'v[0-9.]+')
  ;;
*) usage ;;
esac

for url in "${!new[@]}"; do echo "$url -> ${new[$url]}"; done | sort
[ "$write" = --write ] || exit 0

for url in "${!new[@]}"; do
  files | xargs sed -i "s|\"$url\"|\"${new[$url]}\"|"
done
nix run .#write-flake >&2
nix flake lock >&2
