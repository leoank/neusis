#!/usr/bin/env bash
# Evaluate an example fleet and run its tests against the library in this checkout: its last
# commit, or the commit or tree given.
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
"$root/.github/scripts/consumer.sh" "$work/example" "$work/neusis"
