#!/usr/bin/env bash
# RUN-20261218-gj5tyn (EXP-20261218-gj3pqx): attic watch-store on macOS. Run on rogue from the
# neusis repo root. A throwaway atticd on 127.0.0.1:18080 in a temporary directory, removed at
# the end; nothing installed. attic from the flake's nixpkgs.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
if [ -z "${IN_SHELL:-}" ]; then
  IN_SHELL=1 exec nix shell --inputs-from . nixpkgs#attic-server nixpkgs#attic-client nixpkgs#openssl -c "$0"
fi
log=$here/run.log
: >"$log"
obs() { echo "OBS $*" | tee -a "$log"; }
dir=$(mktemp -d)
pids=()
cleanup() { kill "${pids[@]}" 2>/dev/null; wait 2>/dev/null; rm -rf "$dir"; }
trap cleanup EXIT
export XDG_CONFIG_HOME=$dir/config
export ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64=$(openssl genrsa -traditional 4096 2>/dev/null | base64 | tr -d '\n')
cat >"$dir/atticd.toml" <<TOML
listen = "127.0.0.1:18080"
[database]
url = "sqlite://$dir/db.sqlite?mode=rwc"
[storage]
type = "local"
path = "$dir/storage"
[chunking]
nar-size-threshold = 65536
min-size = 16384
avg-size = 65536
max-size = 262144
TOML
atticd -f "$dir/atticd.toml" --mode monolithic >>"$log" 2>&1 &
pids+=($!)
until curl -s -o /dev/null http://127.0.0.1:18080/; do sleep 0.5; done
tok=$(atticadm -f "$dir/atticd.toml" make-token --sub probe --validity 1h --pull '*' --push '*' --create-cache '*')
attic login local http://127.0.0.1:18080 "$tok" >>"$log" 2>&1
attic cache create local:probe >>"$log" 2>&1
obs "versions $(attic --version 2>&1 | head -1); $(sw_vers -productVersion)"

probe() {
  nix build --no-link --print-out-paths --impure --expr \
    "derivation { name = \"watch-store-probe\"; system = \"aarch64-darwin\"; builder = \"/bin/sh\"; args = [ \"-c\" \"echo $1 > \$out\" ]; }" 2>>"$log"
}
narinfo() { curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $tok" "http://127.0.0.1:18080/probe/$(basename "$1" | cut -c1-32).narinfo"; }

# H2: a path built before watch-store starts
before=$(probe "before-$RANDOM$RANDOM")
attic watch-store local:probe >>"$log" 2>&1 &
pids+=($!)
sleep 5

# H1: built while it watches
t0=$(date +%s)
after=$(probe "after-$RANDOM$RANDOM")
code=000
for _ in $(seq 1 60); do
  code=$(narinfo "$after")
  [ "$code" = 200 ] && break
  sleep 1
done
obs "after: narinfo $code within $(( $(date +%s) - t0 )) s of the build starting"
sleep 5
obs "before: narinfo $(narinfo "$before") (not pushed expected)"
obs "watch-store alive: $(kill -0 "${pids[1]}" 2>/dev/null && echo yes || echo no)"

# Why: watch-store pushes a path when its /nix/store/<path>.lock is removed. Are there lock
# files in the store during a build on macOS? (a build that sleeps 3 s, the store listed meanwhile)
slow=$(nix build --no-link --print-out-paths --impure --expr \
  "derivation { name = \"watch-store-slow\"; system = \"aarch64-darwin\"; builder = \"/bin/sh\"; args = [ \"-c\" \"/bin/sleep 3; echo $RANDOM$RANDOM > \$out\" ]; }" 2>>"$log") &
pids+=($!)
locks=0
for _ in $(seq 1 10); do
  sleep 0.5
  n=$(find /nix/store -maxdepth 1 -name 'watch-store-slow*' 2>/dev/null; ls -d /nix/store/*-watch-store-slow.lock 2>/dev/null | wc -l)
  [ "$(ls -d /nix/store/*-watch-store-slow.lock 2>/dev/null | wc -l)" -gt 0 ] && locks=$((locks + 1))
done
wait "${pids[2]}" 2>/dev/null
obs "lock file seen in /nix/store during the slow build: $locks of 10 looks"

# H3: Nix's post-build-hook (run by the daemon as root after each build) pushing with attic
cat >"$dir/hook.sh" <<HOOK
#!/bin/sh
export XDG_CONFIG_HOME=$XDG_CONFIG_HOME
exec $(command -v attic) push local:probe \$OUT_PATHS
HOOK
chmod 755 "$dir/hook.sh"
t0=$(date +%s)
hooked=$(nix build --no-link --print-out-paths --option post-build-hook "$dir/hook.sh" --impure --expr \
  "derivation { name = \"post-build-probe\"; system = \"aarch64-darwin\"; builder = \"/bin/sh\"; args = [ \"-c\" \"echo $RANDOM$RANDOM > \$out\" ]; }" 2>>"$log")
obs "post-build-hook: narinfo $(narinfo "$hooked") $(( $(date +%s) - t0 )) s after the build started"
grep -iE "error|warn|pushed|watching" "$log" | grep -v '^OBS' | head -5 | sed 's/^/LOG /'
gzip -f "$log"
