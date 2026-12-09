#!/usr/bin/env bash
# EXP-20261209-ep4v62, follow-up to run.sh: run.sh's switches were made by the launchers installed
# before them, which had no push step, so nothing was pushed at switch. Switch lgspark1 and
# lgspark4 again from the same tree (nothing to build): the new launchers push now. lgspark1's is
# its first push (cold narinfo cache); lgspark4 pushed in RUN-20261209-epdpq3 (warm).
# Writes followup.txt here (or $YAJNA_RUN_DIR); removes the copied tree.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@" 2>&1 | tr -d '\r' | sed 's/\.lmb\.internal//g'; }
C=/net/flash/flash/kumar/nix-cache SRC=/ssd/kumar/neusis-src
tar=$(mktemp "${TMPDIR:-/tmp}/neusis-src.XXXXXX"); git -C "$here/../../.." archive -o "$tar" HEAD
: >"$out/followup.txt"
for h in lgspark4 lgspark1; do
  scp -q -o BatchMode=yes "$tar" "$h:/ssd/kumar/neusis-src.tar"
  s "$h" "rm -rf $SRC && mkdir -p $SRC && tar -xf /ssd/kumar/neusis-src.tar -C $SRC && rm -f /ssd/kumar/neusis-src.tar"
  t0=$(date +%s)
  s "$h" "~/.neusis/hosts/$h/bin/launcher switch path:$SRC" >"$out/followup-switch-$h.txt"
  g=$(s "$h" "~/.neusis/hosts/$h/bin/launcher -c 'readlink -f ~/.local/state/nix/profiles/home-manager'" | tail -1)
  echo "R second switch $h took $(( $(date +%s) - t0 )) s; $(grep -E '^neusis: (pushing|pushed|the generation)' "$out/followup-switch-$h.txt" | tr '\n' ' '); generation ${g##*/} in cache: $(s "$h" "test -e $C/\$(echo $g | cut -c12-43).narinfo && echo yes || echo no")" | tee -a "$out/followup.txt"
  s "$h" "rm -rf $SRC"
done
rm -f "$tar"
