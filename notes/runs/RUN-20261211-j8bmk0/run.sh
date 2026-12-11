#!/usr/bin/env bash
# EXP-20261211-htkkp0, the built version: lgspark1, which had no hand-made wrapper, switched to
# the working tree (neusis.proot-home.buildServer: activation writes
# /ssd/kumar/.neusis/bin/nix-daemon-build, which runs `launcher daemon`), then a build for
# rogue's daemon with only ssh-ng://kumar@sandhi-lgspark1.leoank.internal as builder.
# From the repo root on rogue, with the change in the working tree:
#   notes/runs/RUN-20261211-j8bmk0/run.sh
# lgspark1's update state is preset to canary's head first, so the tick leaves it on the tree
# until canary moves. Writes out.txt and results.txt here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/out.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 lgspark1 "$@" </dev/null 2>&1 | tr -d '\r' | sed -E 's/\.lmb\.internal//g'; }
r() { echo "R $*" | tee -a "$log"; }
SRC=/ssd/kumar/neusis-src N=sandhi-lgspark1.leoank.internal
CANARY=$(git -C "$repo" ls-remote origin refs/heads/deploy/canary | cut -f1)

r "base commit $(git -C "$repo" rev-parse --short HEAD), changed files $(git -C "$repo" status --short | grep -c '^ M')"
tar=$(mktemp "${TMPDIR:-/tmp}/neusis-src.XXXXXX")
(cd "$repo" && git ls-files -z | tar --null -T - -cf "$tar")
scp -q -o BatchMode=yes "$tar" lgspark1:/ssd/kumar/neusis-src.tar; rm -f "$tar"
s "rm -rf $SRC && mkdir -p $SRC && tar -xf /ssd/kumar/neusis-src.tar -C $SRC && rm -f /ssd/kumar/neusis-src.tar; echo $CANARY >/ssd/kumar/.neusis/update.seen"
t0=$(date +%s)
s "~/.neusis/hosts/lgspark1/bin/launcher switch path:$SRC" >"$out/switch.txt"
r "switch in $(( $(date +%s) - t0 )) s: $(grep -E '^neusis:' "$out/switch.txt" | tr '\n' ' ')"
r "wrapper: $(s "cat /ssd/kumar/.neusis/bin/nix-daemon-build | tail -1")"

HOSTKEY=$(nix eval --raw "$repo#neusis.machines.lgspark1.hostPubkey" | base64 | tr -d '\n')
BUILDERS="ssh-ng://kumar@$N aarch64-linux /etc/nix/remote-build-key 6 3 big-parallel,benchmark - $HOSTKEY"
NIXPKGS=$(nix eval --raw --impure --expr "(builtins.getFlake \"$repo\").inputs.nixpkgs.outPath")
nonce=$(date +%s)-$$
t0=$(date +%s)
p=$(nix build --no-link --print-out-paths -L --max-jobs 0 --builders "$BUILDERS" --impure \
  --expr "let pkgs = import $NIXPKGS { system = \"aarch64-linux\"; }; in pkgs.runCommand \"j8bmk0-$nonce\" { } \"uname -m > \$out; uname -n >> \$out\"" \
  2>"$out/build.log" | tail -1); rc=$?
r "build exit $rc in $(( $(date +%s) - t0 )) s: $(grep -E "on 'ssh-ng://" "$out/build.log" | head -1 | cut -c1-120)"
r "content: $(tr '\n' ' ' <"$p" 2>/dev/null | sed -E 's/\.lmb\.internal//g')"
s "rm -rf $SRC"
grep -E '^R ' "$log" >"$out/results.txt"
cat "$out/results.txt"
