#!/usr/bin/env bash
# Put the pin moves of move-pins.sh on auto/pins-<kind> and push it (move-pins.yml).
#
#   move-pins-branch.sh releases|tags
#
# Run on a clean checkout of main. If the branch exists, main is merged into it, so fixes
# pushed there stay; flake.nix and flake.lock are taken from main and moved again, since the
# daily bump changes the lock every day. Writes `sha=` to $GITHUB_OUTPUT when there is a
# candidate, and nothing when every pin is current.
set -euo pipefail

# A function, because the checkouts below replace this file while bash reads it.
main() {
  local kind=$1 branch here moves base
  branch=auto/pins-$kind
  here=$(cd "$(dirname "$0")" && pwd)

  moves=$("$here/move-pins.sh" "$kind")
  if [ -z "$moves" ]; then
    echo "Nothing to move."
    exit 0
  fi
  echo "$moves"

  base=$(git rev-parse HEAD)
  git checkout -q --detach
  if git fetch -q origin "$branch" 2>/dev/null; then
    git checkout -q --detach FETCH_HEAD
    if ! git merge -q --no-ff --no-commit "$base"; then
      git checkout -q "$base" -- flake.nix flake.lock
      if [ -n "$(git diff --name-only --diff-filter=U)" ]; then
        echo "::error::$branch conflicts with main: $(git diff --name-only --diff-filter=U | tr '\n' ' ')"
        exit 1
      fi
    fi
    git checkout -q "$base" -- flake.nix flake.lock
  fi
  "$here/move-pins.sh" "$kind" --write >/dev/null

  git add -u
  if ! git diff --cached --quiet || [ -e "$(git rev-parse --git-path MERGE_HEAD)" ]; then
    git commit -q -m "build(flake): move pinned $kind" -m "$moves"
    git push -q origin "HEAD:refs/heads/$branch"
  fi
  [ -z "${GITHUB_OUTPUT:-}" ] || echo "sha=$(git rev-parse HEAD)" >> "$GITHUB_OUTPUT"
}
main "$@"
exit
