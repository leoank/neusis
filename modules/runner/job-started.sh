# What GitHub's runner runs before a job's first step (ACTIONS_RUNNER_HOOK_JOB_STARTED): the job is
# refused unless a trusted signer signed the commit it comes from, its workflow file included. The
# workflow has no say in this, as a check among its own steps would leave it.
#
# SIGNERS is an ssh allowed-signers file, URL where the commits are fetched from, with what
# GIT_SSH_COMMAND says.
#
# A refusal ends the job's process, Runner.Worker. The runner only marks a job as failed whose hook
# fails, and goes on to the steps with `if: always()`.
set -euo pipefail
refuse() {
  echo "::error::$1; the job is refused"
  # time for the line to be sent
  sleep "${REFUSE_WAIT:-3}"
  local pid=$PPID
  while [ "$pid" -gt 1 ]; do
    if [[ $(ps -o command= -p "$pid") == *Runner.Worker* ]]; then
      kill -KILL "$pid"
      break
    fi
    pid=$(ps -o ppid= -p "$pid" | tr -d ' ')
  done
  exit 1
}
# A job that was started by hand to run a commit it is told: whoever may start one could name any.
# (Also of a workflow in an older signed commit, whatever the newest one takes.)
told=$(jq -r '.inputs.ref // empty' "${GITHUB_EVENT_PATH:-/dev/null}" 2>/dev/null) || told=unreadable
[ -z "$told" ] || refuse "it was started by hand for $told, whose signature is not looked at"
repo=$(mktemp -d) || refuse "there is no room to see who signed this commit"
trap 'rm -rf "$repo"' EXIT
git init -q --bare "$repo" || refuse "git does not work here"
for sha in "$GITHUB_SHA" "${GITHUB_WORKFLOW_SHA:-$GITHUB_SHA}"; do
  git -C "$repo" fetch -q --depth 1 --filter=tree:0 "$URL" "$sha" ||
    refuse "$sha could not be fetched to see who signed it"
  git -C "$repo" -c gpg.format=ssh -c gpg.ssh.allowedSignersFile="$SIGNERS" verify-commit "$sha" 2>/dev/null ||
    refuse "$sha is not signed by one this machine trusts"
done
echo "$GITHUB_SHA is signed by one this machine trusts"
