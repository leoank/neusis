#!/usr/bin/env bash
# Three throwaway Brave profiles on curiosity: fresh, merged (settings and flag written into the
# closed profile), policy (merged, with the theme and Dark Reader in a managed policy).
set -euo pipefail
cd "$(dirname "$0")"
out=${YAJNA_RUN_DIR:-$PWD}
host=${BRAVE_HOST:-curiosity}
t=$(ssh "$host" mktemp -d /tmp/brave-exp.XXXXXX)
scp -q prefs.json local-state.json policy.json remote.sh "$host:$t/"
ssh "$host" "cd $t && nix shell nixpkgs#xorg-server nixpkgs#imagemagick nixpkgs#bubblewrap nixpkgs#jq -c bash -c 'bash remote.sh fresh 91 & bash remote.sh merged 92 & bash remote.sh policy 93 & wait; tail -n 3 */log >&2'"
scp -q "$host:$t/*.png" "$host:$t/*.txt" "$out/"
ssh "$host" "rm -rf $t"
cat "$out"/{fresh,merged,policy}.txt
