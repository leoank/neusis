#!/bin/bash
# neusis proot home launcher for @host@ (ADR-0028), written here by home-manager's activation
# (neusis, modules/proot-home); edit it there, not here. It runs outside proot, so it is a
# plain file, not a store link.
#   launcher [zsh args]       a login zsh of this machine's home-manager home, inside proot
#                             with the store bound to /nix and $HOME swapped for
#                             @root@/hosts/@host@/home; the real home's non-dot entries and
#                             @bindBackText@ are bound back in
#   launcher switch [flake]   build homeConfigurations."@configName@" of the flake (default
#                             @flakeText@), activate it inside the swap, push it to the shared
#                             cache if the home has one, then remount the secrets and
#                             (re)start the services with the new launcher
#   launcher services         mount the secrets again and (re)start the home's services
#   launcher exit             in the zsh a login started: end it and drop to that login's bash,
#                             outside the home (`exit` instead logs out)
#   launcher daemon           nix's daemon on stdio over this machine's store, in the swap:
#                             the forced command of the fleet build key (buildServer)
#   launcher tick             run by cron (neusis.proot-home.tick): start the services if they
#                             are down, and with autoUpdate switch to the followed branch's head
#                             (or its testing branch's) once it moved, if a trusted signer
#                             signed it (EXP-20261209-jygrnc, ADR-0031)
#   launcher help             this list
# The home's services (neusis.proot-home.services) run under dinit inside the swap, started
# detached at login when it is not running (EXP-20261207-k9yf4e); `neusis-services` (dinitctl)
# talks to it. Anything missing gives plain bash with one warning line (switch fails instead).
# Inside the home it is `launcher` on PATH. There it runs without a second proot and does
# everything but start or stop dinit, which would then run under that shell's proot rather
# than detached from it; the next login restarts dinit if the services changed.
set -u
H=@root@/hosts/@host@ R=@storeDir@ P=@proot@ N=@nix@ C=@nixCommandsDir@ S=@stateDir@
DD=@dinitServices@ DI=@dinit@ SM=@secretsMount@
inside=${NEUSIS_PROOT_HOME:+1}
case ${1-} in
  help | -h | --help)
    cat <<'EOF'
neusis launcher for @host@: its own home-manager home, behind a swapped $HOME in proot
(docs/lmb/spark-homes.md in neusis)

  launcher                  a login zsh in @host@'s home (an ssh login opens it for you)
  launcher -c '<cmd>'       run one command there (any other arguments go to zsh too)
  launcher switch [flake]   build and activate homeConfigurations."@configName@" of the flake
                            (default @flakeText@; path:<checkout> for an unpushed tree), push it
                            to the shared cache if there is one, then remount the secrets;
                            changed services restart now from outside the home, at your
                            next login from inside it
  launcher services         remount the secrets and (re)start the home's services
  launcher exit             from the zsh an ssh login opened: drop to that login's plain bash,
                            outside the home (`exit` logs out instead)
  launcher tick             what cron runs (@tickSchedule@): restart the services if they are
                            down; follow @updateBranch@ (none if empty), or @updateTesting@
                            when on top of it, when its head is signed by a trusted signer.
                            Log: @stateDir@/log/tick.log
  launcher help             this text

  neusis-services list      the home's services under dinit (also restart <name>, ...)
  neusis-cache-push <path | ./result | .#output>   push closures to the shared cache, signed
  touch @root@/hosts/@host@/disable   stop ssh logins on @host@ from opening this home
EOF
    exit 0
    ;;
esac
fallback() {
  echo "neusis: $*; plain bash" >&2
  NEUSIS_ENV=fallback exec bash -i
}
case ${1-} in
  switch | services | exit | tick | daemon) fail() { echo "neusis: $*" >&2; exit 1; } ;;
  *) fail() { fallback "$@"; } ;;
esac
[ -x "$P" ] || fail "no proot at $P"
[ -x "$N" ] || fail "no nix at $N"
mkdir -p "$H/home" "$R/store" "$R/var/nix" "$R/etc" "$C" "$S/log" || fail "cannot make $H/home, $C or $S"
# home-manager's activate looks for nix-env, nix-build and nix-store only beside the file
# nix-env resolves to, so they are symlinks to a hard link of nix (EXP-20261204-ez0kmz).
[ "$C/nix" -ef "$N" ] || ln -f "$N" "$C/nix" || fail "cannot link $N into $C (not the same filesystem?)"
for c in nix-env nix-build nix-store nix-instantiate nix-collect-garbage nix-channel; do
  [ -L "$C/$c" ] || ln -sfn nix "$C/$c"
done

b=(-b "$R:/nix" -b "$H/home:$HOME")
for x in "$HOME"/* @bindBack@ "@root@"; do
  [ -e "$x" ] && b+=(-b "$x:$x")
done

# cron sets LOGNAME and HOME but not USER, which home-manager's activate needs
export USER=${USER:-$(id -un)}
export PROOT_TMP_DIR=$R NEUSIS_ENV=@host@ NEUSIS_PROOT_HOME=$H NIX_USER_CONF_FILES=$R/etc/nix.conf
unset XDG_CONFIG_HOME XDG_DATA_HOME XDG_STATE_HOME XDG_CACHE_HOME ZDOTDIR
export PATH=$HOME/.nix-profile/bin:$C:$PATH
NIX_CONFIG="experimental-features = nix-command flakes
sandbox = false
store = local
@nixConfig@"
k=$(cat @trustedPublicKeyFiles@ /dev/null 2>/dev/null | tr '\n' ' ')
[ -n "$k" ] && NIX_CONFIG="$NIX_CONFIG
extra-trusted-public-keys = $k"
export NIX_CONFIG

# Inside the home this already is the swap, so run directly: proot under proot stops at the first
# fork in a ptrace stop (seen 2026-12-08).
if [ -n "$inside" ]; then
  swap() { "$@"; }
else
  swap() { "$P" "${b[@]}" "$@"; }
fi

# no systemd inside proot: mount the home's agenix secrets as its user unit would (always
# after a switch, else only when they are not mounted yet). Secrets under $XDG_RUNTIME_DIR
# need a login session; a directory of their own (age.secretsDir) does not.
secrets() {
  swap /bin/sh -c '
    u=$HOME/.config/systemd/user/agenix.service
    [ -e "$u" ] || exit 0
    [ -z "@secretsNeedSession@" ] || [ -n "${XDG_RUNTIME_DIR-}" ] || exit 0
    [ "$1" = always ] || [ ! -e "@secretsDir@" ] || exit 0
    m=$(sed -n "s/^ExecStart=//p" "$u")
    [ -n "$m" ] && "$m" >/dev/null 2>&1 || echo "neusis: agenix could not mount the secrets" >&2' sh "$1"
}

# this machine's crontab runs `launcher tick` (neusis.proot-home.tick), or not when unset; the
# line is marked, so the rest of the crontab is left alone
cron() {
  local want= cur
  command -v crontab >/dev/null || return 0
  [ -z "@tickSchedule@" ] || want="@tickSchedule@ $H/bin/launcher tick >>$S/log/tick.log 2>&1 # neusis-tick"
  cur=$(crontab -l 2>/dev/null)
  [ "$(printf '%s\n' "$cur" | grep -F '# neusis-tick')" = "$want" ] && return 0
  { [ -z "$cur" ] || printf '%s\n' "$cur" | grep -vF '# neusis-tick'; [ -z "$want" ] || echo "$want"; } | crontab - ||
    echo "neusis: could not update the crontab" >&2
}

# dinit for the home's services, detached and inside the swap; restarted when a switch changed
# them or their secrets (agenix's mount script then differs), stopped when the home has none left
services() {
  local pid running= want=
  [ -z "$DD" ] || want="$DD $SM"
  pid=$(cat "$S/dinit.pid" 2>/dev/null)
  [ -n "$pid" ] && grep -qa '/bin/dinit' "/proc/$pid/cmdline" 2>/dev/null && running=1
  if [ -n "$inside" ]; then
    { [ -n "$running" ] && [ "$(cat "$S/dinit.dir" 2>/dev/null)" = "$want" ]; } || [ -z "$running$DD" ] ||
      echo "neusis: the services or their secrets changed; they restart at your next login to @host@" >&2
    return 0
  fi
  cron
  if [ -n "$running" ]; then
    [ -n "$DD" ] && [ "$(cat "$S/dinit.dir" 2>/dev/null)" = "$want" ] && return 0
    # all of them stop together, so while one is at something that must not be cut off (a CI job) they
    # stay as they are; the next tick, or login, tries again
    if [ -n "@busy@" ] && swap /bin/sh -c "@busy@" >/dev/null 2>&1; then
      echo "neusis: the services changed, and restart once the job on @host@ is done" >&2
      return 0
    fi
    "$P" -b "$R:/nix" "$(dirname "$(cat "$S/dinit.bin" 2>/dev/null || echo "$DI/bin/dinit")")/dinitctl" \
      -u -p "$S/dinit.sock" shutdown >/dev/null 2>&1
    for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$pid" 2>/dev/null || break; sleep 0.5; done
    kill -0 "$pid" 2>/dev/null && kill "$pid"
  fi
  rm -f "$S/dinit.pid" "$S/dinit.dir" "$S/dinit.bin"
  [ -n "$DD" ] || return 0
  # fd 9 is a tick's lock: a dinit started by a tick would otherwise hold it for good, and every
  # later tick would give up (2026-12-09)
  setsid nohup "$P" "${b[@]}" "$DI/bin/dinit" -u -q -d "$DD" -p "$S/dinit.sock" -l "$S/log/dinit.log" \
    </dev/null >/dev/null 2>&1 9>&- &
  echo $! >"$S/dinit.pid"
  echo "$want" >"$S/dinit.dir"
  echo "$DI/bin/dinit" >"$S/dinit.bin"
}

# `neusis update follow` inside the swap. A private repository's key is for these calls alone, not
# for the git of whoever logs in.
follow() (
  :
  @gitEnvironment@
  swap @follow@ "$@"
)

# like comin (EXP-20261209-jygrnc, ADR-0031): `neusis update follow`, inside the swap, picks
# @updateBranch@'s new head, or @updateTesting@'s when that is on top of it, once a trusted signer
# signed it; this switches to it. A head is tried once; a failed switch again after an hour. A
# manual `launcher switch` stays until the branch moves.
update() {
  local head flake
  head=$(follow pick "$S" "@updateUrl@" "@updateBranch@" "@updateTesting@" "@allowedSigners@") || return 0
  [ -n "$head" ] || return 0
  # the new launcher's switch, from outside (this process set NEUSIS_PROOT_HOME); it restarts
  # what changed itself
  if flake=$(follow source "$S" "@updateUrl@" "$head") &&
    NEUSIS_PROOT_HOME= "$H/bin/launcher" switch "$flake"; then
    follow done "$S" "$head" ok
    exit 0
  fi
  follow done "$S" "$head" failed
}

case ${1-} in
  daemon)
    # a builder for the fleet (neusis.proot-home.buildServer; EXP-20261209-ge7s2z,
    # EXP-20261211-htkkp0): the user's authorized_keys forces the fleet build key to
    # @stateDir@/bin/nix-daemon-build, which runs this. stdout is the protocol, so nothing else
    # may write to it. Trusted: the clients' daemons copy their own unsigned inputs.
    export NIX_CONFIG="$NIX_CONFIG
extra-experimental-features = daemon-trust-override"
    exec "$P" "${b[@]}" "$N" daemon --stdio --force-trusted
    ;;
  tick)
    [ -z "$inside" ] || fail "launcher tick is cron's, outside the home"
    exec 9>"$S/tick.lock"
    flock -n 9 || exit 0
    f=$S/log/tick.log
    [ ! -f "$f" ] || [ "$(stat -c %s "$f")" -lt 1000000 ] || { tail -c 500000 "$f" >"$f.0" && mv -f "$f.0" "$f"; }
    [ -z "@updateBranch@" ] || update
    secrets missing
    services
    exit 0
    ;;
  switch)
    flake=${2:-@flake@}
    if [ -z "$flake" ]; then
      [ -n "@updateBranch@" ] || fail "switch: give the flake to build from"
      flake=$(follow source "$S" "@updateUrl@" "refs/heads/@updateBranch@") || exit
    fi
    swap /bin/sh -c '
      g=$(nix build --no-link --print-out-paths "$1#homeConfigurations.\"$2\".activationPackage") &&
        "$g/activate" || exit
      # with a shared cache (neusis.proot-home.cache), push the generation so the next machine
      # on this commit fetches what this one built; a failed push leaves the switch done
      c=$g/home-path/bin/neusis-cache-push
      [ ! -x "$c" ] || "$c" "$g" || echo "neusis: the generation was not pushed to the cache" >&2
      ' sh "$flake" "@configName@" || exit
    # the new launcher's own `services`, inside only if this switch was (the setup above set
    # NEUSIS_PROOT_HOME either way)
    [ -n "$inside" ] || unset NEUSIS_PROOT_HOME
    exec "$H/bin/launcher" services
    ;;
  services)
    secrets always
    services
    exit 0
    ;;
  exit)
    # the stub that started this login waits in bash; mark it, then end the shell this ran in
    [ -n "$inside" ] && [ -n "${NEUSIS_STUB_PID-}" ] ||
      fail "launcher exit works in the zsh an ssh login opened; here, type exit"
    : >"$H/exit.$NEUSIS_STUB_PID" && kill -HUP "$PPID"
    exit 0
    ;;
esac

z=$HOME/.nix-profile/bin/zsh
swap /bin/sh -c "test -x '$z'" 2>/dev/null ||
  fallback "no home-manager zsh in this machine's home yet; run $H/bin/launcher switch"
export SHELL=$z
secrets missing
services
[ $# -eq 0 ] && echo "neusis: @host@'s own home; new directories at the top of ~ stay on @host@" >&2
[ -n "$inside" ] && exec "$z" -l "$@"
exec "$P" "${b[@]}" "$z" -l "$@"
