#!/usr/bin/env bash
# RUN-20261216-snrrjr (EXP-20261216-sk2qgz): the attic change proposed for carpenter-shen-lab/neusis,
# checked on the lab's own flake (H1) and in a VM test on its nixpkgs (H2). Run from the neusis
# repo root. LAB: a clone of carpenter-shen-lab/neusis (fetched at ea49d15 if unset). Builds go
# to STORE (default ssh-ng://ank@oppy, a KVM host with the builders).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
STORE=${STORE:-ssh-ng://ank@oppy}
if [ -z "${LAB:-}" ]; then
  LAB=$(mktemp -d)/lab
  git clone -q https://github.com/carpenter-shen-lab/neusis.git "$LAB"
  git -C "$LAB" checkout -q ea49d15
  git -C "$LAB" apply "$here/attic.patch"
fi
log=$here/run.log
: >"$log"

# H1: the lab's spirit with the change
echo "== H1" | tee -a "$log"
nix eval --json "path:$LAB#nixosConfigurations.spirit.config" --apply '
  c: {
    tailscale0 = c.networking.firewall.interfaces.tailscale0.allowedTCPPorts;
    others = builtins.attrNames c.networking.firewall.interfaces;
    tcp = c.networking.firewall.allowedTCPPorts;
    atticd = c.services.atticd.enable;
    env = c.services.atticd.environmentFile;
    listen = c.services.atticd.settings.listen;
    failed = map (a: a.message) (builtins.filter (a: !a.assertion) c.assertions);
  }' 2>&1 | tee -a "$log"
# the unit's ExecStart is the config atticd checked at build time (--mode check-config)
nix build --eval-store auto --store "$STORE" --no-link --print-out-paths \
  "path:$LAB#nixosConfigurations.spirit.config.systemd.units.\"atticd.service\".unit" 2>&1 | tail -3 | tee -a "$log"

# H2: the VM test
echo "== H2" | tee -a "$log"
cp -f "$LAB/machines/spirit/attic.nix" "$here/attic.nix"
nix build --eval-store auto --store "$STORE" --no-link -L -f "$here/test.nix" 2>&1 | tee -a "$log" | grep -E "OBS |error|passed|failed" || true
grep -c "^.*OBS " "$log" || true
