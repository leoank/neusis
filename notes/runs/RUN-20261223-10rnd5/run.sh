#!/usr/bin/env bash
# All of them at once: every neusis module of a class and every upstream module the fleet
# imports, in the bare fixture, compared by root derivation; when the whole set differs, each
# module is left out in turn to name the ones that react. Eval only.
# Run from the repo root: nix develop -c <this script>
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}
nix eval --impure --raw --expr "import $here/sets.nix { flake = \"$(git rev-parse --show-toplevel)\"; }" 2>/dev/null | tee "$out/result.txt"
