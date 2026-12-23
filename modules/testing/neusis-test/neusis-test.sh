# neusis-test: `neusis test`, the tests of a neusis flake (docs/testing.md).
#
# nix-unit evaluates on one core, so the groups are split over --jobs processes run in parallel,
# dealt round-robin in attribute order: 3 ran the suite 2.9x faster on a 14-core Mac, 4 were
# slower than 3 (EXP-20261210-139qnt). --jobs 1 streams results as they come.
help() {
  cat <<'EOF'
Run a fleet's or the library's tests: eval tests, or its checks.

  neusis test [PATH…]          the eval tests whose group starts with PATH, or all (T0)
  neusis test --checks [NAME…] instantiate the checks (T1); with --build, build them (T2, T3)

  --changed [BASE]   only what the change since BASE (default: main) reaches
  --kind KIND        with --checks, one kind: nixos, darwin, home, pkg, vm, stack or run
  --build            with --checks, build them
  --system SYSTEM    another system's tests or checks (default: this one's)
  --jobs N           processes for the eval tests (default: 3)
  --list             only say which
  -- ARG…            for nix-unit, or for nix build
EOF
}
usage() {
  help >&2
  exit 2
}
die() {
  echo "neusis test: $*" >&2
  exit 2
}

sys=$NEUSIS_HOST_SYSTEM jobs=3 checks=0 build=0 list=0 kind="" changed=0 base=main
wanted=()
while [ $# -gt 0 ]; do
  case "$1" in
    -h | --help) help; exit 0 ;;
    --changed)
      changed=1
      # BASE is a commit; anything else after it is a PATH
      if [ $# -ge 2 ] && [ "${2#-}" = "$2" ] && git rev-parse -q --verify "$2^{commit}" >/dev/null 2>&1; then
        base=$2
        shift
      fi
      shift
      ;;
    --checks) checks=1; shift ;;
    --build) build=1; shift ;;
    --list) list=1; shift ;;
    --kind) [ $# -ge 2 ] || usage; kind=$2; shift 2 ;;
    --system) [ $# -ge 2 ] || usage; sys=$2; shift 2 ;;
    --jobs) [ $# -ge 2 ] || usage; jobs=$2; shift 2 ;;
    --) shift; break ;;
    -*) echo "neusis test: unknown option $1" >&2; usage ;;
    *) wanted+=("$1"); shift ;;
  esac
done
[ "$checks" = 1 ] || [ "$build$kind" = 0 ] || die "--build and --kind go with --checks"
case "$kind" in "" | nixos | darwin | home | pkg | vm | stack | run) ;; *) die "no kind of check is called $kind" ;; esac
case "$jobs" in "" | *[!0-9]* | 0) die "--jobs takes a number" ;; esac

# nix-unit evaluates on a thread with the default stack and segfaults on deep derivations
# (texliveFull); raise the stack to the hard limit like `nix` itself does.
ulimit -s "$(ulimit -Hs)" 2>/dev/null || true

# logs, and somewhere for nix-unit to park GC roots
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# nix-unit links the evaluator only, so it does not know the daemon-side settings nix-darwin
# writes to /etc/nix/nix.conf (allowed-users, trusted-users) and warns about each. Those
# warnings are noise for a pure-eval run; drop just them.
quiet() {
  grep -v --line-buffered -e "warning: unknown setting 'allowed-users'" \
                          -e "warning: unknown setting 'trusted-users'" || true
}

# The group of a test file, given without its root: the harness's rule (_harness.nix, groupOf).
group_of() {
  case "$1" in test*) echo "./${1%.test.nix}" ;; *) echo "${1%.test.nix}" ;; esac
}

# A PATH as what groups' names start with, one per line. It may be a file or a directory of the
# tree: a test file is its group, modules/tailscale/ or modules/tailscale/admin.nix every group of
# tailscale/, and a whole root, modules/ or fleet/, the groups of its test files.
prefixes() {
  local path group top f
  if [ "$checks" = 0 ] && [ -e "$1" ] && top=$(git rev-parse --show-toplevel 2>/dev/null); then
    top=$(realpath "$top")
    path=$(realpath --relative-to="$top" "$1")
    case "$path" in
      .) echo; return ;;
      modules | fleet)
        while IFS= read -r f; do group_of "${f#*/}"; done \
          < <(git -C "$top" ls-files --cached --others --exclude-standard -- "$path/*.test.nix")
        return
        ;;
      modules/* | fleet/*)
        group=${path#*/}
        if [ "$group" = "${group%.test.nix}" ]; then
          if [ -d "$1" ]; then group+=/; elif [ "$group" != "${group%/*}" ]; then group=${group%/*}/; fi
        fi
        group_of "$group"
        return
        ;;
    esac
  fi
  echo "$1"
}

# The lines of stdin that start with one of the PATHs given, or all of them.
named() {
  local line w
  while IFS= read -r line; do
    if [ "${#wanted[@]}" = 0 ]; then echo "$line"; fi
    for w in "${wanted[@]}"; do
      case "$line" in "$w"*) echo "$line"; break ;; esac
    done
  done
}

# Each PATH has to name something in the file given, before a change narrows it: else a mistyped
# one, or a BASE that is no commit, would read as "nothing changed".
known() {
  local given w line hit starts=()
  for given in "${wanted[@]}"; do
    hit=0
    while IFS= read -r w; do
      starts+=("$w")
      while IFS= read -r line; do
        case "$line" in "$w"*) hit=1; break ;; esac
      done <"$1"
    done < <(prefixes "$given")
    [ "$hit" = 1 ] || die "$given: no $2 starts so, and it is no commit; --list shows them"
  done
  wanted=("${starts[@]}")
}

names() { # tests | checks
  nix eval --raw ".#$1.$sys" --apply \
    'x: builtins.concatStringsSep "" (map (n: n + "\n") (builtins.attrNames x))' 2> >(quiet >&2)
}

if [ "$checks" = 1 ]; then
  [ "${#wanted[@]}" = 0 ] && [ "$changed" = 1 ] || names checks >"$work/names"
  [ "${#wanted[@]}" = 0 ] || known "$work/names" "check of $sys"
  if [ "$changed" = 1 ]; then
    # exact: a check whose derivation is the base's has the base's result
    status=0
    fleet-diff "$base" WORKTREE --checks --only "^check-$sys-" --show 0 >"$work/diff" || status=$?
    [ "$status" -le 1 ] || die "could not compare with $base"
    sed -nE "s/^(DIFFERENT|ONLY IN B) +check-$sys-([^ ]+).*/\2/p" "$work/diff" >"$work/names"
  fi
  mapfile -t picked < <(named <"$work/names" | { if [ -n "$kind" ]; then grep "^$kind-" || true; else cat; fi; })
  if [ "${#picked[@]}" = 0 ]; then
    [ "$changed" = 1 ] || die "no check of $sys is of that kind"
    echo "no check of $sys differs from $base"
    exit 0
  fi
  if [ "$list" = 1 ]; then
    printf '%s\n' "${picked[@]}"
  elif [ "$build" = 1 ]; then
    nix build --no-link --keep-going "${picked[@]/#/.#checks.$sys.}" "$@"
    echo "🎉 ${#picked[@]} checks of $sys built"
  else
    nix eval --raw ".#checks.$sys" --apply \
      "cs: builtins.concatStringsSep \"\" (map (n: \"\${n}  \${cs.\${n}.drvPath}\n\") [$(printf ' "%s"' "${picked[@]}") ])"
    echo "🎉 ${#picked[@]} checks of $sys instantiate"
  fi
  exit
fi

names tests >"$work/groups"
known "$work/groups" group
if [ "$changed" = 1 ]; then
  git rev-parse -q --verify "$base^{commit}" >/dev/null || die "no commit $base here; name one: --changed BASE"
  neusis-test-select "$base" >"$work/reasons"
  cut -f1 "$work/reasons" | grep -xF -f "$work/groups" >"$work/chosen" || true
  mv -f "$work/chosen" "$work/groups"
fi
mapfile -t groups < <(named <"$work/groups")
if [ "${#groups[@]}" = 0 ]; then
  [ "$changed" = 1 ] || die "this flake has no tests"
  echo "nothing that a test reads changed since $base"
  exit 0
fi
if [ "$changed" = 1 ]; then
  for g in "${groups[@]}"; do
    awk -F '\t' -v g="$g" '$1 == g { printf "%s  (%s)\n", $1, $2 }' "$work/reasons"
  done
  echo
fi
if [ "$list" = 1 ]; then
  [ "$changed" = 1 ] || printf '%s\n' "${groups[@]}"
  exit 0
fi

# The same flake `.#` names (a git tree with its uncommitted changes), read by each shard
# through getFlake.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  flake="git+file://$(git rev-parse --show-toplevel)"
  [ ! -e flake.nix ] || dir=$(git rev-parse --show-prefix)
  [ -z "${dir:-}" ] || flake+="?dir=${dir%/}"
else
  flake="path:$PWD"
fi

shard() { # which of how many, then nix-unit's arguments
  local i=$1 of=$2 g mine="" expr
  shift 2
  for ((g = i; g < ${#groups[@]}; g += of)); do
    mine+=" \"${groups[g]}\""
  done
  expr="let t = (builtins.getFlake \"$flake\").tests.$sys; in
    builtins.listToAttrs (map (g: { name = g; value = t.\${g}; }) [$mine ])"
  nix-unit --gc-roots-dir "$work" --impure --expr "$expr" "$@"
}

[ "$jobs" -le "${#groups[@]}" ] || jobs=${#groups[@]}
if [ "$jobs" -eq 1 ]; then
  status=0
  shard 0 1 "$@" 2> >(quiet >&2) || status=$?
  wait
  exit "$status"
fi

pids=()
for ((i = 0; i < jobs; i++)); do
  shard "$i" "$jobs" "$@" >"$work/shard-$i.log" 2>&1 &
  pids+=("$!")
done

status=0
passed=0
total=0
for ((i = 0; i < jobs; i++)); do
  wait "${pids[i]}" || status=1
  quiet < "$work/shard-$i.log" | grep -v -e "successful$" -e "^$" || true
  if read -r p n < <(grep -oE "[0-9]+/[0-9]+ successful" "$work/shard-$i.log" | tr / ' '); then
    passed=$((passed + p))
    total=$((total + ${n% *}))
  else
    status=1
  fi
done
echo
if [ "$status" -eq 0 ]; then
  echo "🎉 $passed/$total successful ($jobs shards)"
else
  echo "😢 $passed/$total successful ($jobs shards)"
fi
exit "$status"
