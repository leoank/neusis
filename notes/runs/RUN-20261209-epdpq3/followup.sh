#!/usr/bin/env bash
# EXP-20261209-ep4v62, follow-up to run.sh: where a push of an already-cached generation spends
# its time. On lgspark4, for its current generation (all of it in the cache after run.sh):
# nix copy alone (it only checks what the cache has), then touching every narinfo of the closure
# (what push_closure adds), then touching the generation's own narinfo only. Appends to
# followup.txt here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}
ssh -o BatchMode=yes lgspark4 'bash -s' <<'REMOTE' 2>&1 | tr -d '\r' | sed 's/\.lmb\.internal//g' | tee "$out/followup.txt"
. /cephfs/kumar/nix-tools/templates/spark-nix.sh >/dev/null 2>&1
g=$(~/.neusis/hosts/$(hostname -s)/bin/launcher -c "readlink -f ~/.local/state/nix/profiles/home-manager" | tail -1)
echo "R generation ${g##*/}"
t=$(date +%s.%N); nix copy --to "file://$LMB_CACHE?compression=zstd&secret-key=$LMB_KEY.sec" "$g" 2>/dev/null
echo "R nix-copy-only $(echo "$(date +%s.%N) - $t" | bc) s"
t=$(date +%s.%N); nix path-info -r "$g" | cut -c12-43 | sed "s|.*|$LMB_CACHE/&.narinfo|" | xargs -r touch
echo "R touch-whole-closure $(echo "$(date +%s.%N) - $t" | bc) s"
t=$(date +%s.%N); touch "$LMB_CACHE/$(echo "$g" | cut -c12-43).narinfo"
echo "R touch-root-only $(echo "$(date +%s.%N) - $t" | bc) s"
REMOTE
