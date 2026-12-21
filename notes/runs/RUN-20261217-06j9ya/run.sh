#!/usr/bin/env bash
# RUN-20261217-06j9ya (EXP-20261217-06e0c1): H2 and H3 for the attic design with pre-generated
# secrets. Run from the neusis repo root. LAB: the lab clone on branch ank/attic-cache (the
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
"$LAB/scripts/attic-secrets.sh" --plain "$plain" >/dev/null

# H2: the three machines evaluate, on a copy of the clone holding test .age files and key
echo "== H2" | tee -a "$log"
copy=$(cd "$(mktemp -d)" && pwd -P)/lab
cp -R "$LAB" "$copy"
(cd "$copy" && scripts/attic-secrets.sh >/dev/null)
for m in spirit oppy karkinos; do
  nix eval --json "path:$copy#nixosConfigurations.$m.config" --apply '
    c: {
      substituters = builtins.filter (s: builtins.match ".*8080.*" s != null) c.nix.settings.substituters;
      key = builtins.filter (k: builtins.match "neusis:.*" k != null) c.nix.settings.trusted-public-keys;
      watch = c.systemd.services.attic-watch-store.wantedBy;
      cache = c.systemd.services ? attic-cache;
      failed = map (a: a.message) (builtins.filter (a: !a.assertion) c.assertions);
    }' 2>&1 | tail -1 | sed "s/^/$m /" | tee -a "$log"
  nix build --eval-store auto --store "$STORE" --no-link \
    "path:$copy#nixosConfigurations.$m.config.systemd.units.\"attic-watch-store.service\".unit" 2>&1 | tail -2 | tee -a "$log"
done
nix build --eval-store auto --store "$STORE" --no-link \
  "path:$copy#nixosConfigurations.spirit.config.systemd.units.\"attic-cache.service\".unit" \
  "path:$copy#nixosConfigurations.spirit.config.systemd.units.\"atticd.service\".unit" 2>&1 | tail -2 | tee -a "$log"

# H3: the VMs, on the copy with the public key of the plaintext test secrets
echo "== H3" | tee -a "$log"
cp -f "$plain/attic-signing-key.pub" "$copy/machines/common/attic-signing-key.pub"
nix build --eval-store auto --store "$STORE" --no-link -L -f "$here/test.nix" \
  --arg lab "$copy" --arg plain "$plain" 2>&1 | tee -a "$log" | grep -E "OBS |rror|Traceback" || true
rm -rf "$plain" "$copy"
gzip -f "$log"
