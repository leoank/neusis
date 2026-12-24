# neusis-runner: `neusis runner`, this account's GitHub Actions runners (runner.nix).
#
# What they are called and where they keep themselves is in the file NEUSIS_RUNNER_CONFIG names
# (default ~/.config/neusis/runner), which the module writes: URL, NAME, LABELS, COUNT, STATE and
# LISTENER, the runner's program. Its service runs `serve N` through the file `runner-serve` beside
# it, which stays where it is while what it runs changes with a switch. Runner N lives in $STATE/N: its registration, `work/`, where jobs
# run, and `home/`, a home of its own, so that a job neither reads nor writes the account's settings.
usage() {
  cat <<'EOF'
This account's GitHub Actions runners.

  neusis runner status      each runner, whether it is registered and whether it runs
  neusis runner register    register them with the repository; a registration token on stdin
  neusis runner remove      take them off the repository; a removal token on stdin
  neusis runner busy        whether a job is running (its exit status)
  neusis runner serve N     run runner N, as its service does

A token is for one hour, and comes from who administers the repository:

  gh api -X POST repos/OWNER/REPO/actions/runners/registration-token --jq .token |
    ssh HOST neusis runner register

and `remove-token` in place of `registration-token` for remove.
EOF
}
die() {
  echo "neusis runner: $*" >&2
  exit 1
}

cmd=${1:-}
case "$cmd" in
  "" | -h | --help | help) usage; exit 0 ;;
  status | register | remove | busy | serve) shift ;;
  *) echo "neusis runner: no command $cmd" >&2; usage >&2; exit 2 ;;
esac

config=${NEUSIS_RUNNER_CONFIG:-${XDG_CONFIG_HOME:-$HOME/.config}/neusis/runner}
[ -r "$config" ] || die "no $config: this home does not have neusis.runner on"
URL="" NAME="" LABELS="" COUNT=1 STATE="" LISTENER=""
# shellcheck disable=SC1090
. "$config"

name() { if [ "$1" = 1 ]; then echo "$NAME"; else echo "$NAME-$1"; fi; }
registered() { [ -e "$STATE/$1/.runner" ] && [ -e "$STATE/$1/.credentials" ]; }
running() {
  local pid
  pid=$(cat "$STATE/$1/pid" 2>/dev/null) && kill -0 "$pid" 2>/dev/null
}
# whether runner N, or any, has a job: the runner starts a Runner.Worker below itself for each
busy() {
  local n pid
  for n in $(if [ $# -gt 0 ]; then echo "$1"; else seq "$COUNT"; fi); do
    pid=$(cat "$STATE/$n/pid" 2>/dev/null) || continue
    if ps -A -o ppid=,command= | awk -v p="$pid" '$1 == p && /Runner[.]Worker/ { f = 1 } END { exit !f }'; then
      return 0
    fi
  done
  return 1
}
# the runner's program for runner N, in a home of its own
listener() {
  local dir=$STATE/$1
  shift
  mkdir -p "$dir/work" "$dir/home"
  chmod 700 "$dir"
  unset XDG_CONFIG_HOME XDG_CACHE_HOME XDG_DATA_HOME XDG_STATE_HOME SSH_AUTH_SOCK
  # SIGINT is what the runner ends a job and its session by, and a program that is started in the
  # background by a shell, or below one that was, is deaf to it
  HOME=$dir/home RUNNER_ROOT=$dir exec env --default-signal=INT "$LISTENER" "$@"
}
served() { readlink -f "${NEUSIS_RUNNER_SERVED:-/}"; }
token() {
  local t
  [ ! -t 0 ] || echo "neusis runner: the token, then return:" >&2
  read -r t || true
  [ -n "$t" ] || die "no token on stdin (neusis runner --help says where one comes from)"
  # by the environment, which only this account can read, and not as an argument
  export ACTIONS_RUNNER_INPUT_TOKEN=$t
}

case "$cmd" in
  status)
    for n in $(seq "$COUNT"); do
      state="not registered"
      if registered "$n"; then
        state="registered, not running"
        if running "$n"; then state="running"; fi
      fi
      echo "$(name "$n")  $state  ($URL, $LABELS)"
    done
    ;;
  register)
    token
    for n in $(seq "$COUNT"); do
      if registered "$n" && running "$n"; then
        echo "$(name "$n"): registered and running already"
        continue
      fi
      # One that does not run is registered anew: GitHub forgets a runner it has not seen for two
      # weeks, and the credentials it left here are then worth nothing.
      rm -f "$STATE/$n/.runner" "$STATE/$n/.credentials" "$STATE/$n/.credentials_rsaparams"
      (listener "$n" configure --unattended --disableupdate --replace \
        --url "$URL" --name "$(name "$n")" --labels "$LABELS" --work "$STATE/$n/work") ||
        die "$(name "$n") could not be registered"
      echo "$(name "$n"): registered; its service takes jobs within a minute"
    done
    ;;
  remove)
    token
    for n in $(seq "$COUNT"); do
      registered "$n" || continue
      (listener "$n" remove) || die "$(name "$n") could not be removed"
      echo "$(name "$n"): removed"
    done
    ;;
  busy) busy || exit 1 ;;
  serve)
    n=${1:-1}
    mkdir -p "$STATE/$n"
    registered "$n" || echo "$(name "$n") is not registered: neusis runner register" >&2
    # what its service runs now, and whether a switch has changed that since this began
    was=$(served)
    until registered "$n"; do
      sleep "${NEUSIS_RUNNER_WAIT:-20}"
      [ "$(served)" = "$was" ] || exit 0
    done
    # services are stopped with SIGTERM
    (listener "$n" run --startuptype service) &
    pid=$!
    echo "$pid" >"$STATE/$n/pid"
    trap 'kill -INT "$pid" 2>/dev/null || true' TERM INT
    # A switch brings a newer runner, or other settings, and leaves this one running, perhaps in the
    # middle of a job. Between jobs it ends itself then, and its service starts what is there now.
    # (GitHub gives no more jobs to a runner a month behind its latest release.)
    if [ -n "${NEUSIS_RUNNER_SERVED:-}" ]; then
      (
        while sleep "${NEUSIS_RUNNER_CHECK:-60}" && kill -0 "$pid" 2>/dev/null; do
          if [ "$(served)" != "$was" ] && ! busy "$n"; then
            echo "a switch has changed the runner: starting it again" >&2
            kill -INT "$pid"
            break
          fi
        done
      ) &
    fi
    while :; do
      code=0
      wait "$pid" || code=$?
      # a signal ends the wait, not the runner
      kill -0 "$pid" 2>/dev/null || break
    done
    rm -f "$STATE/$n/pid"
    exit "$code"
    ;;
esac
