# When the repository a machine follows is another one: comin takes a branch's head only on top of the
# commit it deployed last, which it keeps across a restart, and one repository's commits are never on
# top of another's. It would fetch and refuse for good, saying so at its debug level only.
#
#   neusis-comin-moved moved DIR URL     whether the comin whose state is in DIR followed another URL
#   neusis-comin-moved forget DIR URL    if so, put its deployments aside and drop its clone; comin
#                                        must not be running
#
# comin rewrites the remote in its clone when it starts, so the clone names the one it followed.
[ $# -eq 3 ] || {
  echo "usage: neusis-comin-moved moved|forget DIR URL" >&2
  exit 2
}
cmd=$1 dir=$2 url=$3

was=$(git config --file "$dir/repository/config" --get remote.origin.url 2>/dev/null) || was=
moved() { [ -n "$was" ] && [ "$was" != "$url" ]; }

case $cmd in
  moved) moved ;;
  forget)
    moved || exit 0
    echo "comin followed $was and now follows $url: it starts afresh" >&2
    [ ! -e "$dir/store.json" ] || mv -f "$dir/store.json" "$dir/store.json.before-move"
    rm -rf "$dir/repository"
    ;;
  *) exit 2 ;;
esac
