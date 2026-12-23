#!/usr/bin/env bash
# Evaluate an example fleet and run its tests against the library in this checkout: its last
# commit, or the commit or tree given. The example's own pins are taken from neusis's lock, so
# what is tested is what the library is tested on.
#
#   example.sh <example> [<commit or tree>]
set -euo pipefail

name=${1:?usage: example.sh <example> [<commit or tree>]}
root=$(git rev-parse --show-toplevel)
work=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$work"' EXIT

mkdir "$work/neusis"
git -C "$root" archive "${2:-HEAD}" | tar -x -C "$work/neusis"
mv "$work/neusis/examples/$name" "$work/example"
cd "$work/example"

overrides=(--override-input neusis "path:$work/neusis")
for input in nixpkgs home-manager flake-parts; do
  overrides+=(--override-input "$input" "$(
    jq -r --arg i "$input" '.nodes[.nodes.root.inputs[$i]].locked | "github:\(.owner)/\(.repo)/\(.rev)"' "$work/neusis/flake.lock"
  )")
done
nix flake lock "${overrides[@]}"

nix flake check --no-build --all-systems
nix run .#neusis-test
