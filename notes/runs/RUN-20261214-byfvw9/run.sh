#!/usr/bin/env bash
# RUN-20261214-byfvw9 (EXP-20261214-byawhm): build the VM test on an x86_64-linux KVM builder
# and keep its OBS lines. From the repo root. STORE (default ssh-ng://ank@oppy) is the KVM host
# it builds on; spirit was too loaded (load ~410) and dropped the first attempt.
set -uo pipefail
d=notes/runs/RUN-20261214-byfvw9
nix build -L --no-link --eval-store auto --store "${STORE:-ssh-ng://ank@oppy}" -f "$d/test.nix" 2>&1 | tee "$d/run.log"
sed -E 's/\x1b\[[0-9;]*m//g' "$d/run.log" | grep -oE 'OBS .*'  >"$d/obs.txt" || true
gzip -9f "$d/run.log"
cat "$d/obs.txt"
