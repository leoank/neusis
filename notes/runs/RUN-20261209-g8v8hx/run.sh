#!/usr/bin/env bash
# EXP-20261209-ep4v62, H3 and the push at switch: with the tree of the commit this run records
# (copied as an archive, so unpushed commits count), from the repo root on rogue:
#   notes/runs/RUN-20261209-g8v8hx/run.sh
# 1. lgspark1 switches from outside its home (its first push to the lab cache, a cold narinfo
#    cache): timed; is its generation in the cache afterwards?
# 2. lgspark4 switches the same way (it pushed its generation in RUN-20261209-epdpq3, so its
#    push should take seconds): timed
# 3. inside lgspark4's home, `neusis-cache-push .#default` of a throwaway flake whose output
#    is unique to this run: timed
# 4. lgspark5 fetches that output by its store path: from the lab cache, signature checked?
# Writes out.txt and results.txt here (or $YAJNA_RUN_DIR). Removes the throwaway flake and the
# copied tree; the pushed paths stay (wanted; the prune ages them out).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
log=$out/out.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@" 2>&1 | tr -d '\r' | sed 's/\.lmb\.internal//g'; }
sec() { echo "== $*" | tee -a "$log"; }
r() { echo "R $*" | tee -a "$log"; }
C=/net/flash/flash/kumar/nix-cache SRC=/ssd/kumar/neusis-src T=/ssd/kumar/cachepush-test
ENV='. /cephfs/kumar/nix-tools/templates/spark-nix.sh >/dev/null 2>&1'
nonce=$(date +%s)-$$
tar=$(mktemp "${TMPDIR:-/tmp}/neusis-src.XXXXXX"); git -C "$here/../../.." archive -o "$tar" HEAD

sec "copy the tree"
r "commit $(git -C "$here/../../.." rev-parse --short HEAD)"
for h in lgspark1 lgspark4 lgspark5; do
  scp -q -o BatchMode=yes "$tar" "$h:/ssd/kumar/neusis-src.tar" &&
    s "$h" "rm -rf $SRC && mkdir -p $SRC && tar -xf /ssd/kumar/neusis-src.tar -C $SRC && rm -f /ssd/kumar/neusis-src.tar && echo copied" | tee -a "$log"
done
rm -f "$tar"

switch() {   # switch a spark from outside its home, timed; then is its generation in the cache?
  local h=$1 t0 g
  t0=$(date +%s)
  s "$h" "~/.neusis/hosts/$h/bin/launcher switch path:$SRC" >"$out/switch-$h.txt"
  r "switch $h exit-line: $(grep -E '^neusis: (pushing|pushed|the generation)' "$out/switch-$h.txt" | tr '\n' ' ')"
  r "switch $h took $(( $(date +%s) - t0 )) s"
  g=$(s "$h" "~/.neusis/hosts/$h/bin/launcher -c 'readlink -f ~/.local/state/nix/profiles/home-manager'" | tail -1)
  r "switch $h generation ${g##*/} in cache: $(s "$h" "test -e $C/\$(echo $g | cut -c12-43).narinfo && echo yes || echo no")"
}

sec "1 lgspark1 switch (first push from it)"; switch lgspark1
sec "2 lgspark4 switch (pushed before)"; switch lgspark4

sec "3 neusis-cache-push inside lgspark4's home"
s lgspark4 "mkdir -p $T && cat > $T/flake.nix <<EOF
{
  inputs.nixpkgs.url = \"github:nixos/nixpkgs/nixos-unstable\";
  outputs = { nixpkgs, ... }: {
    packages.aarch64-linux.default = nixpkgs.legacyPackages.aarch64-linux.runCommand \"cachepush-$nonce\" { } \"echo $nonce > \\\$out\";
  };
}
EOF
echo written" | tee -a "$log"
t0=$(date +%s)
s lgspark4 "~/.neusis/hosts/lgspark4/bin/launcher -c 'cd $T && neusis-cache-push .#default && nix path-info .#default'" >"$out/push.txt"
r "push took $(( $(date +%s) - t0 )) s: $(grep -E '^neusis:' "$out/push.txt" | tr '\n' ' ')"
p=$(grep -oE '/nix/store/[a-z0-9]{32}-cachepush-[0-9-]+' "$out/push.txt" | tail -1)
r "pushed $p; narinfo in cache: $(s lgspark4 "test -e $C/\$(echo $p | cut -c12-43).narinfo && echo yes || echo no")"

sec "4 lgspark5 fetches it"
s lgspark5 "$ENV; nix build --no-link --print-out-paths $p -L 2>&1; cat $p" >"$out/fetch.txt"
r "fetch on lgspark5: $(grep -cE "copying path '$p' from 'file://$C'" "$out/fetch.txt") copy line(s) from the lab cache; content $(tail -1 "$out/fetch.txt") (nonce $nonce)"
r "fetch signature: $(s lgspark5 "$ENV; nix path-info --sigs $p" | grep -o 'lmb-cache-1:' | head -1 || echo none)"

sec "cleanup"
for h in lgspark1 lgspark4 lgspark5; do s "$h" "rm -rf $SRC $T; echo $h clean" | tee -a "$log"; done
grep -E '^R ' "$log" >"$out/results.txt"
cat "$out/results.txt"
