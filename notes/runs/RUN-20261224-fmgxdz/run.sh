#!/usr/bin/env bash
# Read a git repository over ssh with one read-only key, as the machines of a private fleet would
# (EXP-20261224-fmgs09). Without GIT_URL it serves REPO through an sshd of its own on loopback.
#
#   REPO=<a checkout of the fleet> ./run.sh
#   GIT_URL=git@github.com:owner/fleet.git KEY=<private key> KNOWN_HOSTS=<file> BRANCH=main ./run.sh
#
# HOME_NAME is the home whose derivation is compared. Needs git, openssh and nix.
set -euo pipefail

HOME_NAME=${HOME_NAME:-ank@spirit}
work=$(cd "$(mktemp -d)" && pwd -P)
trap '[ ! -f "$work/sshd.pid" ] || kill "$(cat "$work/sshd.pid")"; rm -rf "$work"' EXIT
ok() { echo "ok    $*"; }
bad() { echo "FAIL  $*"; failed=1; }
failed=
took() { local s=$1; shift; "$@"; echo "      $s: $(($(date +%s) - t0)) s"; }

if [ -z "${GIT_URL:-}" ]; then
  repo=$(git -C "${REPO:?}" rev-parse --path-format=absolute --git-common-dir)
  BRANCH=main
  KEY=$work/key KNOWN_HOSTS=$work/known_hosts
  ssh-keygen -q -t ed25519 -N "" -f "$work/key"
  ssh-keygen -q -t ed25519 -N "" -f "$work/host"
  port=22022
  cat >"$work/only-read" <<EOF
#!/bin/sh
case "\$SSH_ORIGINAL_COMMAND" in
  "git-upload-pack "*) exec $(command -v git) -c safe.directory='*' -c uploadpack.allowFilter=true \
    -c uploadpack.allowAnySHA1InWant=true upload-pack "$repo" ;;
  *) echo "read-only key: \$SSH_ORIGINAL_COMMAND" >&2; exit 1 ;;
esac
EOF
  chmod +x "$work/only-read"
  echo "restrict,command=\"$work/only-read\" $(cat "$work/key.pub")" >"$work/authorized_keys"
  cat >"$work/sshd_config" <<EOF
ListenAddress 127.0.0.1:$port
HostKey $work/host
PidFile $work/sshd.pid
AuthorizedKeysFile $work/authorized_keys
PasswordAuthentication no
KbdInteractiveAuthentication no
UsePAM no
StrictModes no
EOF
  "$(command -v sshd)" -f "$work/sshd_config" -E "$work/sshd.log"
  echo "[127.0.0.1]:$port $(cut -d' ' -f1,2 "$work/host.pub")" >"$work/known_hosts"
  GIT_URL=ssh://$(id -un)@127.0.0.1:$port/fleet.git
fi
echo "git $(git --version | cut -d' ' -f3), nix $(nix --version | cut -d' ' -f3), $BRANCH of ${GIT_URL/$(id -un)@127/user@127}"

# nothing but the key: no agent, no configuration, no known host but the one given
export GIT_SSH_COMMAND="ssh -F /dev/null -i $KEY -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=$KNOWN_HOSTS -o GlobalKnownHostsFile=/dev/null"
export GIT_CONFIG_GLOBAL=/dev/null GIT_TERMINAL_PROMPT=0

echo "(a) what neusis update follow does"
t0=$(date +%s)
head=$(git ls-remote "$GIT_URL" "refs/heads/$BRANCH" | cut -f1)
[ -n "$head" ] && ok "ls-remote" || bad "ls-remote"
git init -q --bare "$work/follow.git"
took "commits only" git -C "$work/follow.git" fetch -q --filter=tree:0 "$GIT_URL" "$head"
f() { git -C "$work/follow.git" "$@"; }
old=$(f rev-list --first-parent "$head" | tail -1)
f merge-base --is-ancestor "$old" "$head" && ok "ancestry of $(f rev-list --count "$head") commits"
signers=$work/signers
echo "${PRINCIPAL:-ank@leoank.me} ${SIGNER:-ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFH40XzfXPtcTwJ8FHxHXCaEteylFOwtuw5TaY5CZ5NS}" >"$signers"
f -c gpg.format=ssh -c gpg.ssh.allowedSignersFile="$signers" verify-commit "$head" 2>/dev/null &&
  ok "the signature of the head" || bad "the signature of the head"
du -sk "$work/follow.git" | awk '{ print "      " $1 " KiB" }'

echo "(b) the home from a shallow bare fetch, against a full clone"
t0=$(date +%s)
git init -q --bare "$work/source.git"
took "one commit" git -C "$work/source.git" fetch -q --depth 1 "$GIT_URL" "$head"
git clone -q "$GIT_URL" "$work/full" && git -C "$work/full" checkout -q "$head"
drv() { nix --extra-experimental-features 'nix-command flakes' eval --raw "$1#homeConfigurations.\"$HOME_NAME\".activationPackage.drvPath" 2>"$work/err" || { tail -5 "$work/err" >&2; echo none; }; }
shallow=$(drv "git+file://$work/source.git?rev=$head&shallow=1")
full=$(drv "git+file://$work/full?rev=$head")
[ "$shallow" = "$full" ] && [ "$shallow" != none ] && ok "$(basename "$shallow")" || bad "$shallow is not $full"
# the revision a system records of itself (system.configurationRevision) is there too
[ "$(nix --extra-experimental-features 'nix-command flakes' eval --raw --impure --expr "(builtins.getFlake \"git+file://$work/source.git?rev=$head&shallow=1\").rev")" = "$head" ] &&
  ok "self.rev" || bad "self.rev"

echo "(c) the switch check, from a fetch of the branch's commits"
t0=$(date +%s)
git init -q --bare "$work/check.git"
took "branch" git -C "$work/check.git" fetch -q --filter=tree:0 "$GIT_URL" "+refs/heads/$BRANCH:refs/heads/$BRANCH"
has() { git -C "$work/check.git" merge-base --is-ancestor "$1" "refs/heads/$BRANCH" 2>/dev/null; }
new=$(git -C "$work/full" -c user.name=a -c user.email=a@example.org -c commit.gpgsign=false commit-tree -p "$head" -m new "$head^{tree}")
has "$head" && ok "the head is allowed"
has "$old" && ok "an older commit is allowed"
has "$new" && bad "a commit never pushed is allowed" || ok "a commit never pushed is refused"

echo "(r) the key cannot write"
git -C "$work/full" push -q "$GIT_URL" "$head:refs/heads/written-by-the-experiment" 2>/dev/null &&
  bad "pushed" || ok "a push is refused"
echo "    and nothing works without it"
GIT_SSH_COMMAND="${GIT_SSH_COMMAND/-i $KEY/-i /dev/null}" git ls-remote "$GIT_URL" >/dev/null 2>&1 && bad "read without the key" || ok "no key, no read"

[ -z "$failed" ] && echo "===ALL AS PREDICTED===" || { echo "===NOT AS PREDICTED==="; exit 1; }
