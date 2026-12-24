#!/usr/bin/env bash
# run.sh against GitHub, with a deploy key made for the run: added read-only to the repository, and
# removed again however the run ends. Needs gh, logged in as who administers the repository.
#
#   ./github.sh <owner/repository>
set -euo pipefail
repo=${1:?usage: github.sh <owner/repository>}
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
id=
# shellcheck disable=SC2329 # the trap runs it
clean() {
  [ -z "$id" ] || { gh api -X DELETE "repos/$repo/keys/$id" && echo "deploy key $id removed"; }
  rm -rf "$work"
}
trap clean EXIT
ssh-keygen -q -t ed25519 -N "" -C "temporary, EXP-20261224-fmgs09" -f "$work/key"
id=$(gh api -X POST "repos/$repo/keys" -f title="temporary, EXP-20261224-fmgs09" -f key="$(cat "$work/key.pub")" -F read_only=true --jq .id)
echo "deploy key $id: read_only $(gh api "repos/$repo/keys/$id" --jq .read_only)"
gh api meta --jq '.ssh_keys[]' | sed 's/^/github.com /' >"$work/known_hosts"
GIT_URL="ssh://git@github.com/$repo.git" KEY=$work/key KNOWN_HOSTS=$work/known_hosts BRANCH=main "$here/run.sh"
