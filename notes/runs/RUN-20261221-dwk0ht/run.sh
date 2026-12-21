#!/usr/bin/env bash
# RUN-20261221-dwk0ht (EXP-20261221-dwc865): the candidate boot-profile step of auto-update in
# a mock nix-darwin activation. Run on rogue from the neusis repo root; nothing on the machine
# is changed: the "boot profile" is a nix profile in a temporary directory, the old and new
# "systems" two store paths that exist on any Nix machine (bash and coreutils of nixpkgs).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
log=$here/run.log
: >"$log"
obs() { echo "OBS $*" | tee -a "$log"; }
OLD=$(nix build --no-link --print-out-paths --inputs-from . nixpkgs#hello 2>/dev/null)
NEW=$(nix build --no-link --print-out-paths --inputs-from . nixpkgs#cowsay 2>/dev/null | head -1)
NIXENV=$(command -v nix-env)
BASH5=$(nix build --no-link --print-out-paths --inputs-from . nixpkgs#bash 2>/dev/null | grep -v -- -man | head -1)/bin/bash
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT

# activation <name> <body>: nix-darwin's header, the candidate preActivation, then <body>
activation() {
  cat >"$dir/$1" <<SCRIPT
#!/usr/bin/env -i $BASH5
set -e
set -o pipefail
PATH=/usr/bin:/bin
systemConfig=$NEW
PROFILE=$dir/profile

# --- candidate preActivation step (after neusis-switch-check) ---
if [ -z "\${DRY_RUN:-}" ]; then
  neusisBootWas=\$(readlink -f "\$PROFILE")
  neusisActivating=\$(readlink -f "\$systemConfig")
  if [ "\$neusisBootWas" != "\$neusisActivating" ]; then
    echo "pointing the system profile at \$neusisActivating before activating it" >&2
    $NIXENV -p "\$PROFILE" --set "\$neusisActivating"
    neusisBootBack() {
      neusisRc=\$?
      if [ "\$neusisRc" -ne 0 ]; then
        echo "activation failed (\$neusisRc): pointing the system profile back at \$neusisBootWas" >&2
        $NIXENV -p "\$PROFILE" --set "\$neusisBootWas"
      fi
    }
    trap neusisBootBack EXIT
  fi
fi
# --- end ---

$2
SCRIPT
  chmod +x "$dir/$1"
}
profile() { readlink -f "$dir/profile"; }
name() { case "$1" in "$OLD") echo old ;; "$NEW") echo new ;; *) echo "?$1" ;; esac; }
start() { rm -f "$dir"/profile*; "$NIXENV" -p "$dir/profile" --set "$1" 2>/dev/null; }
case_() { # label start-system body
  start "$2"
  activation "$1" "$3"
  "$dir/$1" >>"$log" 2>&1
  rc=$?
  obs "$1: rc=$rc, boot profile $(name "$(profile)")$( [ -f "$dir/mid" ] && echo ", mid-activation read $(cat "$dir/mid")")"
  rm -f "$dir/mid"
}
mid='m=$(readlink -f "$PROFILE"); [ "$m" = "$systemConfig" ] && echo new > '"$dir"'/mid || echo old > '"$dir"'/mid'

# H1
case_ comin-success "$OLD" "$mid
echo steps; true"
# H2
case_ comin-command-fails "$OLD" "$mid
echo steps; false; echo never"
case_ comin-pipeline-fails "$OLD" "echo a | grep -q zzz | cat
echo never"
case_ comin-exit-3 "$OLD" "(exit 3)"
case_ comin-last-step-fails "$OLD" "echo steps
# postActivation, last
ls /nonexistent-neusis-path"
# H3
case_ rebuild-success "$NEW" "true"
case_ rebuild-fails "$NEW" "false"
# H4
start "$OLD"
activation comin-killed "echo started; sleep 20"
"$dir/comin-killed" >>"$log" 2>&1 &
pid=$!
sleep 2
kill -TERM "$pid"
wait "$pid"
obs "comin-killed (SIGTERM after 2 s): rc=$?, boot profile $(name "$(profile)")"
gzip -f "$log"
