#!/usr/bin/env bash
# RUN-20261218-ft5h64 (EXP-20261218-ft2vw8): how long Nix waits on an unreachable harmonia peer,
# per command or per path. Run from the neusis repo root. LAB: the lab clone on branch ank/attic-cache (the
# change is lab.patch, on carpenter-shen-lab/neusis ea49d15). Test secrets are made fresh with
# the PR's own generator (--plain) in a temporary directory and only ever used by the VMs.
# Builds go to STORE (default ssh-ng://ank@oppy).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
STORE=${STORE:-ssh-ng://ank@oppy}
: "${LAB:?set LAB to the lab clone}"
log=$here/run.log
: >"$log"
plain=$(cd "$(mktemp -d)" && pwd -P)/secrets
"$LAB/scripts/cache-secrets.sh" --plain "$plain" >/dev/null

copy=$(cd "$(mktemp -d)" && pwd -P)/lab
cp -R "$LAB" "$copy"
# the VMs, on the copy with the public keys of the plaintext test secrets
echo "== VMs" | tee -a "$log"
cp -f "$plain/harmonia-signing-key.pub" "$plain/attic-signing-key.pub" "$copy/machines/common/"
nix build --eval-store auto --store "$STORE" --no-link -L -f "$here/test.nix" \
  --arg lab "$copy" --arg plain "$plain" 2>&1 | tee -a "$log" | grep -E "OBS |rror|Traceback" || true
rm -rf "$plain" "$copy"
gzip -f "$log"
