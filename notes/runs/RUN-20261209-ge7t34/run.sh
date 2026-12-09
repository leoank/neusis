#!/usr/bin/env bash
# EXP-20261209-ge7s2z (phase item S7c): rogue's nix-daemon offloads aarch64-linux builds to
# lgspark4, whose nix runs inside proot, reached with the fleet build key forced to the spark's
# nix daemon. From the repo root on rogue:
#   notes/runs/RUN-20261209-ge7t34/run.sh
# setup  the wrapper on lgspark4's /ssd and the forced-command line in kumar's authorized_keys
#        (backed up first; added once)
# H1     a trivial runCommand unique to this run, built with only the spark as builder
# H2     GNU hello rebuilt from source (a nonce attribute), timed
# H3     both outputs valid in rogue's store
# The spark's address comes from `ssh -G lgspark4` at run time and is replaced by <lgspark4> in
# everything written here (out.txt, results.txt, h*.log). Leaves the key line and the wrapper in
# place (the builder route); to remove them, delete the line ending in neusis-fleet-build from
# ~/.ssh/authorized_keys and /ssd/kumar/.neusis/bin/nix-daemon-build on lgspark4.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/out.txt; : >"$log"
ADDR=$(ssh -G lgspark4 2>/dev/null | awk '$1 == "hostname" { print $2 }')
scrub() { sed -e "s/$ADDR/<lgspark4>/g" -e 's/\.lmb\.internal//g'; }
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@" 2>&1 | tr -d '\r' | scrub; }
sec() { echo "== $*" | tee -a "$log"; }
r() { echo "R $*" | scrub | tee -a "$log"; }
W=/ssd/kumar/.neusis/bin/nix-daemon-build
PUB=$(cat "$repo/modules/secrets/common/remote-build.pub")
HOSTKEY=$(printf %s "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIM/ti7Nb9eyAK/qCN0J1eavIoPKqwCsRP9Np1JqyF9LT" | base64 | tr -d '\n')
BUILDERS="ssh-ng://kumar@$ADDR aarch64-linux /etc/nix/remote-build-key 4 1 big-parallel,benchmark - $HOSTKEY"
nonce=$(date +%s)-$$
NIXPKGS=$(nix eval --raw --impure --expr "(builtins.getFlake \"$repo\").inputs.nixpkgs.outPath")

sec "setup on lgspark4"
s lgspark4 "bash -s" <<EOF | tee -a "$log"
set -e
mkdir -p ${W%/*}
cat > $W <<'EOS'
#!/usr/bin/env bash
# neusis: the fleet build key's forced command (EXP-20261209-ge7s2z, authorized_keys
# restrict,command=): nix daemon --stdio inside proot over this spark's store. It lives on the
# spark's /ssd, so on machines without it the key runs nothing.
E=/ssd/kumar/proot-exp R=/ssd/kumar/proot-exp/store-termux
export XDG_CACHE_HOME=\$R/cache NIX_USER_CONF_FILES=\$R/etc/nix.conf PROOT_TMP_DIR=\$R
k=\$(cat \$HOME/.config/nix/lmb-cache-1.pub 2>/dev/null)
export NIX_CONFIG="experimental-features = nix-command flakes daemon-trust-override
sandbox = false
store = local
max-jobs = auto
substituters = file:///net/flash/flash/kumar/nix-cache https://cache.nixos.org https://cache.nixos-cuda.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M= \$k"
exec \$E/bin/termux/bin/proot -b \$R:/nix \$E/bin/nix daemon --stdio --force-trusted
EOS
chmod 0755 $W
grep -q 'neusis-fleet-build' ~/.ssh/authorized_keys || {
  cp -p ~/.ssh/authorized_keys ~/.ssh/authorized_keys.bak-$(date +%F)
  echo 'restrict,command="$W" $PUB neusis-fleet-build (EXP-20261209-ge7s2z)' >> ~/.ssh/authorized_keys
}
echo "wrapper \$(test -x $W && echo ok); key lines \$(grep -c neusis-fleet-build ~/.ssh/authorized_keys); authorized_keys \$(stat -c %a ~/.ssh/authorized_keys)"
EOF

build() {   # build an expression for aarch64-linux with only the spark as builder, timed
  local tag=$1 expr=$2 t0 rc p
  t0=$(date +%s)
  nix build --no-link --print-out-paths -L --max-jobs 0 --builders "$BUILDERS" --impure \
    --expr "let pkgs = import $NIXPKGS { system = \"aarch64-linux\"; }; in $expr" \
    >"$out/$tag.path" 2>"$out/$tag.raw"; rc=$?
  scrub <"$out/$tag.raw" >"$out/$tag.log"; rm -f "$out/$tag.raw"
  p=$(tail -1 "$out/$tag.path")
  r "$tag exit $rc in $(( $(date +%s) - t0 )) s; output ${p##*/}"
  r "$tag builder lines: $(grep -cE "on 'ssh-ng://" "$out/$tag.log"); $(grep -E "on 'ssh-ng://" "$out/$tag.log" | head -1 | cut -c1-140)"
  r "$tag copied to the builder: $(grep -E "copying [0-9]+ paths?|copying path .* to 'ssh-ng" "$out/$tag.log" | wc -l) line(s)"
  echo "$p"
}

sec "H1 a trivial build"
p1=$(build h1 "pkgs.runCommand \"s7c-$nonce\" { } \"uname -srm > \$out; uname -n >> \$out\"" | tail -1)
r "h1 content: $(cat "$p1" 2>/dev/null | tr '\n' ' ')"

sec "H2 hello from source"
p2=$(build h2 "pkgs.hello.overrideAttrs (o: { S7C_NONCE = \"$nonce\"; })" | tail -1)

sec "H3 outputs in rogue's store"
for p in "$p1" "$p2"; do r "h3 ${p##*/}: $(nix path-info --sigs "$p" 2>&1 | awk '{ print (NF > 1 ? "valid, sigs " $2 : "valid, unsigned") }')"; done

r "nonce $nonce"
grep -E '^R ' "$log" >"$out/results.txt"
rm -f "$out"/h*.path
cat "$out/results.txt"
