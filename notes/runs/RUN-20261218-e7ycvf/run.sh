#!/usr/bin/env bash
# RUN-20261218-e7ycvf (EXP-20261218-e7thr5): harmonia on every lab machine, attic on spirit
# beside it. Run from the neusis repo root. LAB: the lab clone on branch ank/attic-cache (the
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

# H1: the three machines evaluate, on a copy of the clone holding test .age files and keys
echo "== H1" | tee -a "$log"
copy=$(cd "$(mktemp -d)" && pwd -P)/lab
cp -R "$LAB" "$copy"
(cd "$copy" && scripts/cache-secrets.sh >/dev/null)
ls "$copy/secrets/common" "$copy/machines/common"/*.pub | tee -a "$log"
for m in spirit oppy karkinos; do
  nix eval --json "path:$copy#nixosConfigurations.$m.config" --apply '
    c: {
      substituters = builtins.filter (s: builtins.match ".*:(5000|8080).*" s != null) c.nix.settings.substituters;
      keys = builtins.filter (k: builtins.match "neusis.*" k != null) c.nix.settings.trusted-public-keys;
      harmonia = c.services.harmonia.cache.enable;
      bind = c.services.harmonia.cache.settings.bind;
      ports = c.networking.firewall.interfaces.tailscale0.allowedTCPPorts;
      watch = c.systemd.services ? attic-watch-store;
      atticd = c.services.atticd.enable;
      failed = map (a: a.message) (builtins.filter (a: !a.assertion) c.assertions);
    }' 2>&1 | tail -1 | sed "s/^/$m /" | tee -a "$log"
  nix build --eval-store auto --store "$STORE" --no-link \
    "path:$copy#nixosConfigurations.$m.config.systemd.units.\"harmonia.service\".unit" 2>&1 | tail -2 | tee -a "$log"
done
nix build --eval-store auto --store "$STORE" --no-link \
  "path:$copy#nixosConfigurations.spirit.config.systemd.units.\"attic-cache.service\".unit" \
  "path:$copy#nixosConfigurations.spirit.config.systemd.units.\"atticd.service\".unit" 2>&1 | tail -2 | tee -a "$log"

# H2-H5: the VMs, on the copy with the public keys of the plaintext test secrets
echo "== H2-H5" | tee -a "$log"
cp -f "$plain/harmonia-signing-key.pub" "$plain/attic-signing-key.pub" "$copy/machines/common/"
nix build --eval-store auto --store "$STORE" --no-link -L -f "$here/test.nix" \
  --arg lab "$copy" --arg plain "$plain" 2>&1 | tee -a "$log" | grep -E "OBS |rror|Traceback" || true
rm -rf "$plain" "$copy"
gzip -f "$log"
