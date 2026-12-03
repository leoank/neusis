#!/usr/bin/env bash
# RUN-20261203-ctg3xq (EXP-20261203-ct89yt): what OpenTofu plans for ghost001 at 100 GB boot +
# 100 GB /srv. Read-only: a plan, never an apply. The sizes are changed in a scratch edit of
# modules/infra/oci-anklab.nix, which is restored on exit (the flake has no hook to override
# a stack's module from outside). Needs the operator's tf.env (OCI profile, state passphrase).
#
#   notes/runs/RUN-20261203-ctg3xq/run.sh     # from the repo root
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
out=notes/runs/RUN-20261203-ctg3xq
stack=modules/infra/oci-anklab.nix

git diff --quiet -- "$stack" || { echo "run.sh: $stack has local changes; refusing" >&2; exit 1; }
trap 'git checkout -- "$stack"' EXIT
sed -i.bak -e 's/bootVolumeGb = 50;/bootVolumeGb = 100;/' -e 's/dataVolumeGb = 150;/dataVolumeGb = 100;/' "$stack"
rm -f "$stack.bak"
grep -q 'bootVolumeGb = 100;' "$stack" && grep -q 'dataVolumeGb = 100;' "$stack"

set +e
nix run .#oci-anklab.plan -- -detailed-exitcode -no-color -lock=false > "$out/plan.raw" 2>&1
code=$?
# The compartment and resource OCIDs come from the operator's tf.env, not the repo: redacted.
sed -E 's/ocid1\.[a-z0-9.]+\.[a-z0-9]*\.?[a-z0-9-]*\.[a-z0-9]+/<ocid>/g' "$out/plan.raw" > "$out/plan.txt"
rm -f "$out/plan.raw"
set -e
echo "plan exit code: $code (0 no changes, 1 error, 2 changes)" | tee -a "$out/plan.txt"
# The actions per resource, for the run page.
grep -E '^\s+# .* (will be|must be)|^Plan:|Error:|forces replacement' "$out/plan.txt" | tee "$out/summary.txt" || true
