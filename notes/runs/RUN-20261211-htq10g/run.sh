#!/usr/bin/env bash
# EXP-20261211-htkkp0: lgspark4 as rogue's builder under its sandhi name, and sandhi's
# throughput against the lab route. From the repo root on rogue:
#   notes/runs/RUN-20261211-htq10g/run.sh
# H1  a trivial runCommand unique to this run and GNU hello rebuilt from source (a nonce
#     attribute), with only ssh-ng://kumar@sandhi-lgspark4.leoank.internal as builder (the
#     fleet key, forced on the spark to its nix daemon in proot; lgspark4's host key pinned)
# H2  256 MB piped through ssh, three times over each route; ping times
# The lab route's address is never written: ank's ssh config resolves `lgspark4`, and every
# output passes a scrub. Writes out.txt, results.txt and h*.log here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/out.txt; : >"$log"
ADDR=$(ssh -G lgspark4 2>/dev/null | awk '$1 == "hostname" { print $2 }')
scrub() { sed -E -e "s/$ADDR/<lgspark4>/g" -e 's/\.lmb\.internal//g' -e 's/(10|100|172|192)\.[0-9]+\.[0-9]+\.[0-9]+/<addr>/g'; }
sec() { echo "== $*" | tee -a "$log"; }
r() { echo "R $*" | scrub | tee -a "$log"; }
N=sandhi-lgspark4.leoank.internal
HOSTKEY=$(nix eval --raw "$repo#neusis.machines.lgspark4.hostPubkey" | base64 | tr -d '\n')
BUILDERS="ssh-ng://kumar@$N aarch64-linux /etc/nix/remote-build-key 4 1 big-parallel,benchmark - $HOSTKEY"
nonce=$(date +%s)-$$
NIXPKGS=$(nix eval --raw --impure --expr "(builtins.getFlake \"$repo\").inputs.nixpkgs.outPath")

build() {   # build an expression for aarch64-linux with only the spark as builder, timed
  local tag=$1 expr=$2 t0 rc p
  t0=$(date +%s)
  nix build --no-link --print-out-paths -L --max-jobs 0 --builders "$BUILDERS" --impure \
    --expr "let pkgs = import $NIXPKGS { system = \"aarch64-linux\"; }; in $expr" \
    >"$out/$tag.path" 2>"$out/$tag.raw"; rc=$?
  scrub <"$out/$tag.raw" >"$out/$tag.log"; rm -f "$out/$tag.raw"
  p=$(tail -1 "$out/$tag.path")
  r "$tag exit $rc in $(( $(date +%s) - t0 )) s; output ${p##*/}"
  r "$tag builder: $(grep -E "on 'ssh-ng://" "$out/$tag.log" | head -1 | cut -c1-140)"
  echo "$p"
}

sec "H1 builds over the sandhi name"
r "resolves to $(dscacheutil -q host -a name $N | awk '/ip_address/ { print $2 }' | head -1)"
p1=$(build h1 "pkgs.runCommand \"htkkp0-$nonce\" { } \"uname -srm > \$out; uname -n >> \$out\"" | tail -1)
r "h1 content: $(cat "$p1" 2>/dev/null | tr '\n' ' ')"
p2=$(build h2 "pkgs.hello.overrideAttrs (o: { HTKKP0_NONCE = \"$nonce\"; })" | tail -1)
for p in "$p1" "$p2"; do r "h1 ${p##*/}: $(nix path-info "$p" >/dev/null 2>&1 && echo valid || echo missing)"; done

sec "H2 throughput, 256 MB, three times per route"
for route in "$N" lgspark4; do
  name=$([ "$route" = lgspark4 ] && echo lab || echo sandhi)
  for i in 1 2 3; do
    t0=$(python3 -c 'import time; print(time.time())')
    head -c 268435456 /dev/zero | ssh -o BatchMode=yes -o ConnectTimeout=10 kumar@"$route" 'cat >/dev/null'
    rc=$?
    t1=$(python3 -c 'import time; print(time.time())')
    r "h2 $name run $i rc=$rc $(python3 -c "print(f'{256/($t1-$t0):.1f} MB/s in {$t1-$t0:.1f} s')")"
  done
  r "h2 $name ping: $(ping -c 5 -q "$( [ "$name" = lab ] && echo "$ADDR" || echo "$N")" 2>&1 | tail -1)"
done

r "nonce $nonce"
grep -E '^R ' "$log" >"$out/results.txt"
rm -f "$out"/h*.path
cat "$out/results.txt"
