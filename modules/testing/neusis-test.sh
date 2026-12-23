# Run neusis's nix-unit suite for this system — or for
# $NEUSIS_TEST_SYSTEM, which lets a Linux CI runner evaluate the
# Darwin test set (pure eval, nothing is built). Extra args go
# to nix-unit.
#
# nix-unit evaluates on one core, so the groups are split over
# $NEUSIS_TEST_JOBS processes (default 3) run in parallel, dealt
# round-robin in attribute order: 3 ran the suite 2.9x faster on
# a 14-core Mac, 4 were slower than 3 (EXP-20261210-139qnt).
# NEUSIS_TEST_JOBS=1 runs it as one process, streaming results.
sys="${NEUSIS_TEST_SYSTEM:-$NEUSIS_HOST_SYSTEM}"
jobs="${NEUSIS_TEST_JOBS:-3}"

# nix-unit evaluates on a thread with the default stack and
# segfaults on deep derivations (texliveFull); raise the
# stack to the hard limit like `nix` itself does.
ulimit -s "$(ulimit -Hs)" 2>/dev/null || true

# nix-unit wants somewhere to park GC roots; give it a scratch dir.
roots=$(mktemp -d)
trap 'rm -rf "$roots"' EXIT

# nix-unit links the evaluator only, so it does not know the
# daemon-side settings nix-darwin writes to /etc/nix/nix.conf
# (allowed-users, trusted-users) and warns about each. Those
# warnings are noise for a pure-eval run; drop just them.
quiet() {
  grep -v --line-buffered -e "warning: unknown setting 'allowed-users'" \
                          -e "warning: unknown setting 'trusted-users'" || true
}

if [ "$jobs" -le 1 ]; then
  status=0
  nix-unit --gc-roots-dir "$roots" --flake ".#tests.$sys" "$@" \
    2> >(quiet >&2) \
    || status=$?
  wait
  exit "$status"
fi

# The same flake `.#` names (a git tree with its uncommitted changes),
# read by each shard through getFlake.
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  flake="git+file://$(git rev-parse --show-toplevel)"
  [ ! -e flake.nix ] || dir=$(git rev-parse --show-prefix)
  [ -z "${dir:-}" ] || flake+="?dir=${dir%/}"
else
  flake="path:$PWD"
fi
read -r -a groups <<< "$(nix eval --raw ".#tests.$sys" \
  --apply 'ts: builtins.concatStringsSep " " (builtins.attrNames ts)' 2> >(quiet >&2))"

pids=()
for ((i = 0; i < jobs; i++)); do
  mine=""
  for ((g = i; g < ${#groups[@]}; g += jobs)); do
    mine+=" \"${groups[g]}\""
  done
  expr="let t = (builtins.getFlake \"$flake\").tests.$sys; in
    builtins.listToAttrs (map (g: { name = g; value = t.\${g}; }) [$mine ])"
  nix-unit --gc-roots-dir "$roots" --impure --expr "$expr" "$@" \
    > "$roots/shard-$i.log" 2>&1 &
  pids+=("$!")
done

status=0
passed=0
total=0
for ((i = 0; i < jobs; i++)); do
  wait "${pids[i]}" || status=1
  quiet < "$roots/shard-$i.log" | grep -v -e "successful$" -e "^$" || true
  if read -r p n < <(grep -oE "[0-9]+/[0-9]+ successful" "$roots/shard-$i.log" | tr / ' '); then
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
