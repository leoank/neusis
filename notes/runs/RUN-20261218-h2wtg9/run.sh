#!/usr/bin/env bash
# RUN-20261218-h2wtg9 (EXP-20261218-gj3pqx): the post-build-hook of neusis's attic module
# (modules/agnosticModules/attic.nix), built from a darwin evaluation of it, pushing builds on
# rogue: in the background, without holding up the build. Run on rogue from the neusis repo root. A throwaway atticd on 127.0.0.1:18080 in a temporary directory, removed at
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


# the module's hook, for this server and a token file in $dir
printf '%s' "$tok" >"$dir/token"
hook=$(TOKEN_FILE=$dir/token nix build --no-link --print-out-paths --impure --expr '
  let
    f = builtins.getFlake (toString ./.);
    cfg = f.neusis.lib.tests.evalDarwin {
      modules = [
        f.darwinModules.attic
        {
          neusis.services.attic = {
            enable = true;
            endpoint = "http://127.0.0.1:18080";
            cache = "probe";
            publicKey = "x:x";
            push = { enable = true; tokenFile = builtins.getEnv "TOKEN_FILE"; };
          };
        }
      ];
    };
  in
  cfg.nix.settings.post-build-hook' 2>>"$log")
obs "hook $(basename "$hook")"
narinfo() { curl -s -o /dev/null -w '%{http_code}' -H "Authorization: Bearer $tok" "http://127.0.0.1:18080/probe/$(basename "$1" | cut -c1-32).narinfo"; }
build() {
  nix build --no-link --print-out-paths --option post-build-hook "$hook" --impure --expr \
    "derivation { name = \"$1\"; system = \"aarch64-darwin\"; builder = \"/bin/sh\"; args = [ \"-c\" \"$2 echo $RANDOM$RANDOM > \$out\" ]; }" 2>>"$log"
}
wait200() {
  local t0=$(date +%s) code=000
  for _ in $(seq 1 60); do code=$(narinfo "$1"); [ "$code" = 200 ] && break; sleep 1; done
  echo "$code after $(( $(date +%s) - t0 )) s"
}

# a small build: in the cache, and the build returned promptly
t0=$(date +%s); out=$(build hook-small ""); obs "small: build returned in $(( $(date +%s) - t0 )) s; narinfo $(wait200 "$out")"
# a 20 MB output: the build still returns before the upload is done
t0=$(date +%s); big=$(build hook-big "/bin/dd if=/dev/urandom of=/dev/stdout bs=1m count=20 2>/dev/null | /usr/bin/base64 > \$out; exit 0;"); obs "big ($(du -sh "$big" 2>/dev/null | cut -f1)): build returned in $(( $(date +%s) - t0 )) s; narinfo $(wait200 "$big")"
# the server down: the build still succeeds
kill "${pids[0]}"; sleep 1
t0=$(date +%s); down=$(build hook-down ""); obs "server down: build rc=$? in $(( $(date +%s) - t0 )) s, path $( [ -e "$down" ] && echo present || echo missing)"
obs "push log tail: $(sudo -n tail -2 /var/log/neusis-attic-push.log 2>/dev/null | tr '\n' ' ' | cut -c1-200 || echo unreadable)"
gzip -f "$log"
