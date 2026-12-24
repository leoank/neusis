# neusis-ts: `neusis ts`, the tailnets of this machine and of the person at it.
#
# The machine's profiles and a person's admin programs are configured in two places, a system and
# a home, and only one neusis-ts is found on PATH. So this one holds no configuration: both
# install it, and it runs what they left in
#   /etc/neusis/ts/<profile>          make the profile the active one (tailscale.nix)
#   ~/.config/neusis/ts/<command>     authkey, routes and devices (admin.nix)
system=${NEUSIS_TS_SYSTEM:-/etc/neusis/ts}
admin=${XDG_CONFIG_HOME:-$HOME/.config}/neusis/ts

profiles() {
  local p
  for p in "$system"/*; do [ ! -d "$p" ] || basename "$p"; done
}

usage() {
  echo "Switch this machine's tailnet, and administer tailnets."
  echo
  local p
  p=$(profiles | paste -sd'|' -)
  if [ -n "$p" ]; then
    echo "  neusis ts switch <$p>"
    echo "      make it the machine's active tailnet"
  fi
  if [ -d "$admin/authkey" ]; then
    echo "  neusis ts authkey <tailnet> status|rotate"
    echo "      the auth key machines join with"
    echo "  neusis ts routes <tailnet> <router> [--apply]"
    echo "      grant and enable what a subnet router advertises"
    echo "  neusis ts devices <tailnet> list|prune|rename"
    echo "      a tailnet's devices"
  fi
  [ -n "$p" ] || [ -d "$admin/authkey" ] || echo "Nothing here: no tailnet is configured on this machine or for you."
}

case "${1:-}" in
  "" | -h | --help | help) usage ;;
  switch)
    p=${2:-}
    # a name from the listing, never a path; and no more, since switching acts at once. (Not
    # `profiles | grep -q`: grep leaves at the match, and under pipefail that is a failure.)
    known=$(profiles)
    if [ $# -ne 2 ] || [ -z "$p" ] || ! grep -qxF -- "$p" <<<"$known"; then
      echo "usage: neusis ts switch <$(profiles | paste -sd'|' -)>" >&2
      exit 2
    fi
    exec "$system/$p/bin/neusis-ts-$p"
    ;;
  authkey | routes | devices)
    c=$1
    shift
    [ -x "$admin/$c/bin/neusis-ts-$c" ] || {
      echo "neusis ts $c: not installed here (neusis.tailscale.admin.enable)" >&2
      exit 1
    }
    exec "$admin/$c/bin/neusis-ts-$c" "$@"
    ;;
  *)
    echo "neusis ts: no command $1" >&2
    usage >&2
    exit 2
    ;;
esac
