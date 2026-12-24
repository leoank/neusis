# neusis-access: `neusis access`, who may do what on which machine of a fleet, and why.
#
# It decides nothing: lib.access.report (_access.nix) is the whole answer for every user,
# permission and machine, and this prints parts of it. REPORT is that report as a file (tests);
# otherwise the fleet in --flake is evaluated, by default the repository it is run in.
help() {
  cat <<'EOF'
Show who may do what on which machine of a fleet, and why.

  neusis access list                             every account and its permissions
  neusis access who <machine>                    the accounts of one machine
  neusis access why <user> <permission> <machine>
      the bindings and forbids that decide it; exits 1 when the answer is no

  --flake REF   the fleet (default: the repository you are in)
EOF
}
usage() {
  help >&2
  exit 2
}
die() {
  echo "neusis access: $*" >&2
  exit 2
}

flake=.
args=()
while [ $# -gt 0 ]; do
  case "$1" in
    -h | --help | help) help; exit 0 ;;
    --flake) [ $# -ge 2 ] || usage; flake=$2; shift 2 ;;
    -*) echo "neusis access: unknown option $1" >&2; usage ;;
    *) args+=("$1"); shift ;;
  esac
done
set -- "${args[@]}"
[ $# -gt 0 ] || { help; exit 0; }

case "$1/$#" in list/1 | who/2 | why/4) ;; *) usage ;; esac

if [ -n "${REPORT:-}" ]; then
  report=$(cat "$REPORT")
else
  report=$(nix --extra-experimental-features 'nix-command flakes' eval --json "$flake#neusis.lib.access.report") ||
    die "could not read the fleet in $flake"
fi
ask() { jq -r "$@" <<<"$report"; }
machine() {
  ask -e --arg m "$1" '.machines | has($m)' >/dev/null ||
    die "no machine $1; there are: $(ask '.machines | keys | join(", ")')"
}

# without `login` an account is closed, whatever else its roles permit
accounts='def perms: [to_entries[] | select(.value.allowed) | .key]
    | join(", ") + (if index("login") then "" else " (closed)" end) | ltrimstr(" ");
  def rows($m): .machines[$m] | (if .manage != "system" then " *" elif (.system | endswith("darwin")) then " +" else "" end) as $by | .users | to_entries[] | select(.value.account) | "\($m)\($by)\t\(.key)\t\(.value.permissions | perms)";'

mac="neusis gives keys and nix trust there, and macOS decides who is an administrator or may log in"

# neusis sets up no accounts where it manages only homes
note() {
  if ask -e "[.machines[$1] | select(.manage != \"system\")] != []" >/dev/null; then
    echo "* neusis manages only the homes there: the machine's own accounts decide"
  fi
  if ask -e "[.machines[$1] | select(.manage == \"system\" and (.system | endswith(\"darwin\")))] != []" >/dev/null; then
    echo "+ $mac"
  fi
}

case "$1" in
  list)
    { printf 'MACHINE\tUSER\tMAY\n'; ask "$accounts"' (.machines | keys[]) as $m | rows($m)'; } | column -t -s $'\t'
    note ""
    ;;
  who)
    machine "$2"
    { printf 'MACHINE\tUSER\tMAY\n'; ask --arg m "$2" "$accounts"' rows($m)'; } | column -t -s $'\t'
    note "\"$2\""
    ;;
  why)
    machine "$4"
    ask -e --arg u "$2" --arg m "$4" '.machines[$m].users | has($u)' >/dev/null || die "no user $2 in this fleet"
    ask -e --arg u "$2" --arg p "$3" --arg m "$4" '.machines[$m].users[$u].permissions | has($p)' >/dev/null ||
      die "no role of $4's lab has the permission $3; they have: $(ask --arg u "$2" --arg m "$4" '.machines[$m].users[$u].permissions | keys | join(", ")')"
    ask --arg u "$2" --arg p "$3" --arg m "$4" --arg mac "$mac" '
      def on: if .machines == "*" then "the whole lab" else (.machines | join(", ")) end;
      .machines[$m] as $on | $on.users[$u].permissions[$p]
      | "\(if .allowed then "yes" else "no" end): \($u) \(if .allowed then "may" else "may not" end) \($p) on \($m) (lab \($on.lab))",
        (.permits[] | "  permitted as \(.role) on \(on)"),
        (.forbids[] | "  forbidden on \(on), which wins"),
        (if .permits == [] then "  no binding gives \($u) a role with \($p) there" else empty end),
        (if $on.manage != "system" then "  but neusis manages only the homes there: the machine\u0027s own accounts decide"
         elif ($on.system | endswith("darwin")) and $p != "nix-trusted" then "  but \($mac)" else empty end)'
    ask -e --arg u "$2" --arg p "$3" --arg m "$4" '.machines[$m].users[$u].permissions[$p].allowed' >/dev/null || exit 1
    ;;
esac
