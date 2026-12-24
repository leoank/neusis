# neusis-data: `neusis data`, the shared data of this machine (shared-data.nix, which gives ROOT,
# GROUP, GROUP_ID, and a line each: DIRECTORIES "<path> <mode> <owner>", MEMBERS, MOUNTS).
help() {
  cat <<'EOF'
Check the shared data's layout, and archive the home of someone who left.

  neusis data check            compare the group, the members and the directories with the
                               configuration; exits 1 when something differs
  neusis data archive <user>   move a closed account's home to the archive, as root's
  neusis data lay-out          make the directories (the machine does it at boot and on a switch)
EOF
}
die() {
  echo "neusis data: $*" >&2
  exit 1
}
root_only() { [ "$(id -u)" = 0 ] || die "$1 needs root"; }

# Make a directory with its owner and mode, or set the mode of one that is there and already its
# owner's. Members can write to some of the directories these are in, so what is at <path> may be a
# link to anywhere, or a directory of someone else's moved there to have it opened: go into it, and
# change only what we are standing in, and only if it is at <path> itself and was the owner's.
directory() {
  local path=$1 mode=$2 owner=$3 group=$4 made=0 has
  if [ ! -e "$path" ] && [ ! -L "$path" ]; then
    mkdir -m 0700 "$path"
    made=1
  fi
  (
    cd -P -- "$path" || exit 1
    [ "$PWD" = "$path" ] || die "$path is a link to $PWD: left alone"
    has=$(stat -c %U .)
    # Root's is taken for the owner in two cases: just made, with nothing in it that this could give
    # away, or mounted here, since a file system mounts as root's and no member can move a mount. (A
    # device other than the parent's is not enough: a btrfs subvolume has one and can be moved.)
    if [ "$has" = root ]; then
      if [ "$made" = 1 ] && [ -z "$(ls -A)" ]; then has=$owner; fi
      if mountpoint -q .; then has=$owner; fi
    fi
    [ "$has" = "$owner" ] || die "$path belongs to $has, not $owner: left alone"
    chown "$owner:$group" . && chmod "$mode" .
  )
}

lay_out() {
  root_only lay-out
  local path mode owner bad=0
  while read -r path mode owner; do
    # What a member did to a directory of their own is told, here and by `check`, and fails nothing:
    # other services wait for this one, and one member must not stop them.
    directory "$path" "$mode" "$owner" "$GROUP" || [ "$owner" != root ] || bad=1
  done <<<"$DIRECTORIES"
  # File managers put deleted files in a .Trash at the top of a file system, or make one for the
  # user if they can write there. Here they cannot; nor can anyone put another directory in its
  # place, which would be opened to everyone.
  directory "$ROOT/users/.Trash" 1777 root root || bad=1
  return "$bad"
}

check() {
  local bad=0 path mode owner want have user
  differs() {
    echo "$*"
    bad=1
  }
  have=$(getent group "$GROUP" | cut -d: -f3) || true
  [ "$have" = "$GROUP_ID" ] || differs "the group $GROUP has the id ${have:-none}, not $GROUP_ID"
  while read -r user; do
    [ -n "$user" ] || continue
    have=" $(id -nG "$user" 2>/dev/null) " || true
    [[ $have == *" $GROUP "* ]] || differs "$user is not in $GROUP"
  done <<<"$MEMBERS"
  while read -r path; do
    [ -z "$path" ] || mountpoint -q "$path" || differs "$path is not a mount"
  done <<<"$MOUNTS"
  while read -r path mode owner; do
    want="${mode#0} $owner:$GROUP"
    have=$(stat -c '%a %U:%G' "$path" 2>/dev/null) || have="not there"
    [ "$have" = "$want" ] || differs "$path is $have, not $want"
  done <<<"$DIRECTORIES"
  [ "$bad" = 1 ] || echo "as configured: $GROUP, its members and the directories under $ROOT"
  return "$bad"
}

archive() {
  local user=$1 entry uid home shell expires to
  root_only archive
  entry=$(getent passwd -- "$user") || die "no account $user"
  IFS=: read -r _ _ uid _ _ home shell <<<"$entry"
  [ "$uid" -ge 1000 ] || die "$user is a system account"
  expires=$(getent shadow -- "$user" | cut -d: -f8)
  if [ "${shell##*/}" != nologin ] && { [ -z "$expires" ] || [ "$expires" -gt $(($(date +%s) / 86400)) ]; }; then
    die "$user can still log in: take \`login\` from them in the lab's access and switch first"
  fi
  [ -d "$home" ] || die "$user has no home at $home"
  if pgrep -u "$uid" >/dev/null; then die "$user still has processes running"; fi
  to="$ROOT/users/_archive/${user}_$(date +%F)"
  [ ! -e "$to" ] || die "$to is there already"
  echo "moving $home to $to"
  mv -T -- "$home" "$to"
  # -h: a link in a home may point anywhere, and what it points at is not theirs to give
  chown -hR "root:$GROUP" "$to"
  chmod 0750 "$to"
  echo "done. $ROOT/users/$user and $ROOT/scratch/$user stay as they are; now take $user out of the lab"
}

case "${1:-help}/$#" in
  help/* | --help/* | -h/*) help ;;
  check/1) check ;;
  archive/2) archive "$2" ;;
  lay-out/1) lay_out ;;
  *)
    help >&2
    exit 2
    ;;
esac
