# neusis update check — refuse to activate a commit comin would replace
# (docs/auto-update-spec.md §9.5).
#
#   neusis update check REV URL BRANCH [BRANCH…]
#
# Succeeds when one of the BRANCHes of the git repository at URL already
# contains REV, the commit the new system was built from; those are the
# branches comin deploys (the deploy group's, then the host's testing
# branch). Fails otherwise: comin would deploy the branch head over this
# system, and on a first enrollment that head may not run comin at all,
# which removes comin. It only warns, and succeeds, when it can't tell: REV
# unknown or built from a dirty tree, or the repository out of reach.
#
# It fetches the branch's commits, without their files. A private
# repository is read with what GIT_SSH_COMMAND says; before the first
# switch that brings the key it is out of reach, and the check warns.
#
# `$NEUSIS_STATE_DIR/force-switch` (default /var/lib/neusis-auto-update)
# skips the check once; the file is removed.

[ $# -ge 3 ] || {
  echo "usage: neusis update check REV URL BRANCH [BRANCH…]" >&2
  exit 2
}
rev=$1
url=$2
shift 2
force=${NEUSIS_STATE_DIR:-/var/lib/neusis-auto-update}/force-switch
export GIT_TERMINAL_PROMPT=0

warn() { echo "neusis update check: warning: $*" >&2; }

if [ -e "$force" ]; then
  rm -f "$force"
  warn "force-switch set, not checking $rev against $*"
  exit 0
fi
case "$rev" in
  "")
    warn "unknown revision; comin will replace this system with the head of $1 on its next deploy"
    exit 0
    ;;
  *-dirty)
    warn "built from uncommitted changes; comin will replace them with the head of $1 on its next deploy"
    exit 0
    ;;
esac

repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
unknown() {
  warn "could not read $url to see whether $1 contains $rev; switching anyway"
  exit 0
}
heads=$(timeout 30 git ls-remote "$url" "${@/#/refs/heads/}") || unknown "$1"
git init -q --bare "$repo"
for branch in "$@"; do
  head=$(awk -v r="refs/heads/$branch" '$2 == r { print $1 }' <<<"$heads")
  [ -n "$head" ] || continue
  [ "$head" != "$rev" ] || exit 0
  timeout 120 git -C "$repo" fetch -q --filter=tree:0 "$url" "refs/heads/$branch" || unknown "$branch"
  if git -C "$repo" merge-base --is-ancestor "$rev" FETCH_HEAD 2>/dev/null; then exit 0; fi
done

cat >&2 <<EOF
neusis update check: refusing to activate $rev: no branch comin follows ($*)
contains it yet. comin would deploy the head of $1 over this system, and on
a first enrollment that head may not run comin at all, which removes it.
Push the commit to main and wait until CI promotes it to $1, or, to switch
anyway (comin still replaces it later):

  sudo mkdir -p ${force%/*} && sudo touch $force
EOF
exit 1
