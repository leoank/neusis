#!/usr/bin/env bash
# EXP-20261202-paxk6w: one spark builds under proot, the others get the result, (a) from a signed
# file cache on Ceph, (b) over ssh straight into their store. From the repo root on rogue:
#   notes/runs/RUN-20261202-paxmah/run.sh        (BUILDER=lgspark4 RECEIVER=lgspark5 by default)
# Needs the proot-termux setup of RUN-20261202-p70j5h on both. The ssh step runs from here in the
# foreground with the agent forwarded (ssh -A), so the builder can log in to the receiver.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}/out; mkdir -p "$out"
B=${BUILDER:-lgspark4} V=${RECEIVER:-lgspark5} E=/ssd/kumar/proot-exp
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
for h in "$B" "$V"; do
  s "$h" "mkdir -p $E/lab && rm -rf $E/cache-out/*.tsv"
  rsync --chmod=u+w "$here/lab/flake.nix" "$here/lab/flake.lock" "$h:$E/lab/"
  rsync --chmod=u+wx "$here/cache.sh" "$h:$E/cache.sh"
done
# ONLY=ssh reruns just the ssh route (attempt 2), keeping the Ceph results already in out/
if [ "${ONLY:-}" != ssh ]; then
s "$B" "$E/cache.sh push"
s "$V" "$E/cache.sh fetch"
fi
s "$V" "$E/cache.sh daemon-wrapper"
s "$B" "$E/cache.sh build-ssh"
s -A "$B" "$E/cache.sh copy-ssh $V"
p=$(s "$B" "cat $E/cache-out/ssh-path")
s "$V" "$E/cache.sh check-ssh $p"
for h in "$B" "$V"; do rsync -r "$h:$E/cache-out/" "$out/"; done
cat "$out"/*.tsv | column -t -s $'\t'
