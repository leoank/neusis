# What GitHub's runner runs before a job's first step (ACTIONS_RUNNER_HOOK_JOB_STARTED): the job is
# refused unless a trusted signer signed the commit it comes from, its workflow file included. The
# workflow has no say in this, as a check among its own steps would leave it.
#
# SIGNERS is an ssh allowed-signers file, URL where the commits are fetched from, with what
# GIT_SSH_COMMAND says.
set -euo pipefail
repo=$(mktemp -d)
trap 'rm -rf "$repo"' EXIT
git init -q --bare "$repo"
for sha in "$GITHUB_SHA" "${GITHUB_WORKFLOW_SHA:-$GITHUB_SHA}"; do
  if ! git -C "$repo" fetch -q --depth 1 --filter=tree:0 "$URL" "$sha"; then
    echo "::error::$sha could not be fetched to see who signed it; the job is refused"
    exit 1
  fi
  if ! git -C "$repo" -c gpg.format=ssh -c gpg.ssh.allowedSignersFile="$SIGNERS" verify-commit "$sha" 2>/dev/null; then
    echo "::error::$sha is not signed by one this machine trusts; the job is refused"
    exit 1
  fi
done
echo "$GITHUB_SHA is signed by one this machine trusts"
