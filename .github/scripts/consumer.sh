#!/usr/bin/env bash
# Evaluate a fleet that uses the library, and run its tests, against a tree of the library. The
# fleet's pins are taken from neusis's lock, so what is tested is what the library is tested on.
#
#   consumer.sh <fleet's directory> <neusis tree>
set -euo pipefail
cd "$1"
neusis=$2

overrides=(--override-input neusis "path:$neusis")
# <the input's name here> <its name in neusis's lock>
for input in nixpkgs home-manager flake-parts darwin flake-file import-tree; do
  grep -qE "^ *$input(\.url)? *=" flake.nix || continue
  overrides+=(--override-input "$input" "$(
    jq -r --arg i "$input" '.nodes[.nodes.root.inputs[$i]].locked | "github:\(.owner)/\(.repo)/\(.rev)"' "$neusis/flake.lock"
  )")
done
nix flake lock "${overrides[@]}"

nix flake check --no-build --all-systems
nix run .#neusis-test
