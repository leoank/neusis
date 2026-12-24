#!/usr/bin/env bash
# The jobs of workflow runs, with the machine each ran on and how long it took, as GitHub has them.
#
#   trial.sh <owner/repository> <run id>…
set -euo pipefail
repo=${1:?usage: trial.sh <owner/repository> <run id>…}
shift
for run in "$@"; do
  gh api "repos/$repo/actions/runs/$run/jobs?filter=latest" --jq '.jobs[] |
    "\(.run_id) \(.conclusion) \((.completed_at | fromdate) - (.started_at | fromdate)) s on \(.runner_name): \(.name)"'
done
