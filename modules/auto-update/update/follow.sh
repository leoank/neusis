# neusis update follow: which commit a standalone home-manager home should switch to, like comin (ADR-0031).
# Shared by the spark homes' cron tick (modules/proot-home, which runs it inside the
# swap) and the home-update timer (../home.nix).
#
#   neusis update follow pick STATE URL BRANCH TESTING SIGNERS
#     Print the commit to switch to, or nothing. It is BRANCH's head, or TESTING's (empty for
#     none) when that branch is on top of BRANCH, as comin's testing branch; and only once it
#     moved, and only if a key in SIGNERS (an ssh allowed-signers file) signed it. A head is
#     tried once, a failed one again after an hour; one that is not signed is not tried again.
#   neusis update follow source STATE URL REV
#     Fetch that commit's (or refs/heads/<branch>'s) files and print the flake reference to build it from, so nix needs no
#     access to URL of its own (a private repository is read with what GIT_SSH_COMMAND says).
#   neusis update follow done STATE REV ok|failed
#     Record how the switch to REV went.
#
# STATE holds `update.seen`, the last head handled (or "<rev> failed"); `follow.git`, a bare
# repository with the commits only (no trees or blobs), for the ancestry and the signature; and
# `source.git`, one with the files of the last commit built.
set -euo pipefail

cmd=${1-}
shift || true
case $cmd in
  pick)
    state=$1 url=$2 branch=$3 testing=$4 signers=$5
    mkdir -p "$state"
    refs=("refs/heads/$branch")
    [ -z "$testing" ] || refs+=("refs/heads/$testing")
    heads=$(git ls-remote "$url" "${refs[@]}") || exit 0
    main=$(awk -v r="refs/heads/$branch" '$2 == r { print $1 }' <<<"$heads")
    [ -n "$main" ] || exit 0
    test=""
    [ -z "$testing" ] || test=$(awk -v r="refs/heads/$testing" '$2 == r { print $1 }' <<<"$heads")

    repo=$state/follow.git
    [ -d "$repo" ] || git init -q --bare "$repo"
    want=$main which=$branch
    if [ -n "$test" ] && [ "$test" != "$main" ]; then
      if git -C "$repo" fetch -q --filter=tree:0 "$url" "$main" "$test" &&
        git -C "$repo" merge-base --is-ancestor "$main" "$test"; then
        want=$test which=$testing
      fi
    fi

    seen=$(cat "$state/update.seen" 2>/dev/null || true)
    [ "$seen" != "$want" ] || exit 0
    if [ "$seen" = "$want failed" ] && [ -z "$(find "$state/update.seen" -mmin +60)" ]; then
      exit 0
    fi
    echo "neusis: $(date -Is) $which is at $want" >&2
    if ! git -C "$repo" fetch -q --filter=tree:0 "$url" "$want"; then
      echo "neusis: $want could not be fetched; trying again at the next check" >&2
      exit 0
    fi
    if ! git -C "$repo" -c gpg.ssh.allowedSignersFile="$signers" -c gpg.ssh.program=ssh-keygen \
      verify-commit "$want" 2>/dev/null; then
      echo "neusis: $want is not signed by a trusted signer; not switching" >&2
      echo "$want" >"$state/update.seen"
      exit 0
    fi
    echo "$want"
    ;;
  source)
    state=$1 url=$2 want=$3
    mkdir -p "$state"
    # made anew each time: it is one commit, and nix has copied what it built from
    repo=$(cd "$state" && pwd -P)/source.git
    rm -rf "$repo"
    # on a branch, which HEAD names, since nix warns of a repository without one
    git init -q --bare --initial-branch=source "$repo"
    git -C "$repo" fetch -q --depth 1 "$url" "$want:refs/heads/source"
    rev=$(git -C "$repo" rev-parse HEAD)
    echo "git+file://$repo?rev=$rev&shallow=1"
    ;;
  done)
    state=$1 rev=$2 result=$3
    if [ "$result" = ok ]; then
      echo "$rev" >"$state/update.seen"
      echo "neusis: $(date -Is) switched to $rev" >&2
    else
      echo "$rev failed" >"$state/update.seen"
      echo "neusis: $(date -Is) the switch to $rev failed; trying again in an hour" >&2
    fi
    ;;
  *)
    echo "usage: neusis update follow pick STATE URL BRANCH TESTING SIGNERS | source STATE URL REV | done STATE REV ok|failed" >&2
    exit 2
    ;;
esac
