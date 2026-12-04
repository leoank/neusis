#!/usr/bin/env bash
# EXP-20261204-evhv4d, follow-up to run.sh (attempt 2 of two of its probes): the stub's cost on
# hex (run.sh's timing line printed nothing, a quoting slip), and where the ~/.nix-profile and
# ~/.local/state/nix already in the shared home point (read-only). From the repo root on rogue.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
rsync --chmod=u+w "$here/bashrc" hex:.neusis-exp-stub
s hex 'bash -s' <<'EOS' | tee "$here/followup.txt"
n=50
t() { local a b; a=$(date +%s%N); for i in $(seq $n); do "$@" >/dev/null 2>&1; done; b=$(date +%s%N); echo $(( (b - a) / n / 1000000 )); }
echo "H3 hex interactive bash start, mean of $n: without stub $(t bash --norc -i -c true) ms, with stub $(t bash --rcfile $HOME/.neusis-exp-stub -i -c true) ms"
rm -f ~/.neusis-exp-stub
for f in ~/.nix-profile ~/.local/state/nix/profile ~/.local/state/nix/profiles; do
  [ -L "$f" ] && echo "OLD $f -> $(readlink "$f")"; [ -d "$f" ] && [ ! -L "$f" ] && echo "OLD $f/: $(ls "$f" | tr '\n' ' ')"
done
ls -la --time-style=+%F ~/.local/state/nix ~/.local/state/nix/profiles 2>/dev/null | awk '{print "OLD", $6, $7, $8, $9, $10}'
EOS
