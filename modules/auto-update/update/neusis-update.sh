# neusis-update: `neusis update`, what moves deploy branches and the machines that follow them.
# Each command is a program of its own (update.nix), which units call by its store path.
usage() {
  cat <<'EOF'
Follow, check and promote the commits this fleet's machines update to.

  neusis update watch
      comin's builds on this machine, live
  neusis update check REV OWNER/REPO BRANCH [BRANCH…]
      whether a branch that comin follows has the commit yet
  neusis update promote --groups FILE [--candidate SHA --gated true|false] [--push]
      move the deploy branches (CI's promote workflow)
  neusis update follow pick|done …
      the step of a home that updates itself
EOF
}

cmd=${1:-}
shift || true
case "$cmd" in
  "" | -h | --help | help) usage ;;
  watch | check | promote | follow) exec "neusis-update-$cmd" "$@" ;;
  *)
    echo "neusis update: no command $cmd" >&2
    usage >&2
    exit 2
    ;;
esac
