#!/usr/bin/env bash
# EXP-20261202-k46pnt: curiosity builds closures for the store dir /ssd/kumar/nix/store and
# lgspark1 substitutes them from a signed file:// cache, natively, without root.
# From the repo root on rogue (ssh to curiosity and lgspark1):
#   notes/runs/RUN-20261202-k46qd1/run.sh [hello|pydev|hm ...]      (default: hello)
# Writes results.tsv and logs into this directory (or $YAJNA_RUN_DIR)/out.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}/out; mkdir -p "$out"
targets=("$@"); [ ${#targets[@]} -eq 0 ] && targets=(hello)
flakes=$here/../RUN-20261202-jxehjd          # the report's test flakes, copied there
B=${BUILDER:-curiosity} H=${SPARK:-lgspark1}
STORE=/ssd/kumar/nix/store                     # the logical store dir, on both machines
S=/var/tmp/lgspark-s3                          # on the builder: chroot store, cache, key
L=/ssd/kumar/s3                                # on lgspark1: cache copy, config, static nix
NP=github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010
tsv=$out/results.tsv; [ -f "$tsv" ] || printf 'target\tstep\tstatus\tseconds\tdetail\n' >"$tsv"
rec() { printf '%s\t%s\t%s\t%s\t%s\n' "$@" | tee -a "$tsv"; }
sshb() { ssh -o BatchMode=yes "$B" "$@"; }
sshh() { ssh -o BatchMode=yes "$H" "$@"; }

installable() { # <target> <flake dir as seen on that host>
  case $1 in
    hello) echo "$NP#hello" ;;
    pydev) echo "path:$2/pydev-test#devShells.aarch64-linux.default.inputDerivation" ;;
    hm)    echo "path:$2/hm-test#homeConfigurations.test.activationPackage" ;;
  esac
}

# --- builder: chroot store with the lgspark store dir, a signing key, the test flakes
sshb "mkdir -p $S/flakes && nix --version && df -h /var/tmp | tail -1" | tee "$out/builder-env.log"
rsync -r --chmod=u+w "$flakes/pydev-test" "$flakes/hm-test" "$B:$S/flakes/"
sshb "[ -f $S/key.sec ] || { nix key generate-secret --key-name lgspark-s3-1 >$S/key.sec; chmod 600 $S/key.sec; }
      nix key convert-secret-to-public <$S/key.sec" >"$out/key.pub"
BSTORE="local?root=$S/root&store=$STORE"
BOPTS="--extra-experimental-features 'nix-command flakes' --option substituters '' --option max-jobs auto --option cores 0"

# --- lgspark1: the static nix from EXP-20261202-jvnbjz, a config that knows only our cache
nx=$(nix build --no-link --print-out-paths "path:$flakes/bins#packages.aarch64-linux.nix" | grep -v -- '-man$')
# the store and state dirs must exist and the store be named: otherwise nix (2.35) silently
# falls back to a chroot store in ~/.local/share/nix/root, on NFS (EXP-20261202-jvnbjz, attempt 2)
sshh "mkdir -p $L/bin $L/cache $L/xdg-cache $L/flakes $STORE /ssd/kumar/nix/var/nix /ssd/kumar/nix/var/log/nix"
rsync -L --chmod=u+w "$nx/bin/nix" "$H:$L/bin/nix"
rsync -r --chmod=u+w "$flakes/pydev-test" "$flakes/hm-test" "$H:$L/flakes/"
LENV="export NIX_STORE_DIR=$STORE NIX_STATE_DIR=/ssd/kumar/nix/var/nix NIX_LOG_DIR=/ssd/kumar/nix/var/log/nix \
  XDG_CACHE_HOME=$L/xdg-cache NIX_USER_CONF_FILES=$L/nix.conf
  export NIX_CONFIG=\$'experimental-features = nix-command flakes\nsandbox = false\nmax-jobs = auto\nsubstituters = file://$L/cache\ntrusted-public-keys = $(cat "$out/key.pub")\nrequire-sigs = true\nstore = local'
  touch $L/nix.conf; N=$L/bin/nix"

for t in "${targets[@]}"; do
  bi=$(installable "$t" "$S/flakes"); li=$(installable "$t" "$L/flakes")
  # 1. builder: how much must be built, then build it, timed
  sshb "nix build --store '$BSTORE' $BOPTS --dry-run '$bi'" >"$out/$t.builder-dry.log" 2>&1 || true
  n=$(grep -oE '[0-9]+ derivations? will be built|these [0-9]+ derivations' "$out/$t.builder-dry.log" | grep -oE '[0-9]+' | head -1 || true)
  # 1b. seed the fixed-output sources from cache.nixos.org instead of their upstreams
  #     (savannah answered 502/504 on 2026-12-02, as in the report's §3): fetch each into the
  #     builder's /nix/store, add the same content to the chroot store, check the path matches
  s=$SECONDS
  sshb "nix derivation show -r --store '$BSTORE' $BOPTS '$bi'" 2>"$out/$t.seed.log" \
    | python3 -I "$here/seed_fods.py" >"$out/$t.fods.txt" 2>>"$out/$t.seed.log"
  sshb "while read -r mode h name want; do
          [ -e \"$S/root\$want\" ] && { echo \"have \$want\"; continue; }
          r=; [ \$mode = nar ] && r=--recursive
          p=\$(nix-store --print-fixed-path \$r sha256 \"\$h\" \"\$name\") || { echo \"FAIL hash \$name\"; continue; }
          nix-store -r \"\$p\" >/dev/null 2>&1 || { echo \"FAIL fetch \$p\"; continue; }
          got=\$(nix store add --store '$BSTORE' $BOPTS --mode \$mode --hash-algo sha256 --name \"\$name\" \"\$p\")
          [ \"\$got\" = \"\$want\" ] && echo \"seeded \$want\" || echo \"FAIL mismatch \$got != \$want\"
        done" <"$out/$t.fods.txt" >>"$out/$t.seed.log" 2>&1
  rec "$t" seed-fods - $((SECONDS - s)) "$(grep -c '^seeded' "$out/$t.seed.log") seeded, $(grep -c '^have' "$out/$t.seed.log") present, $(grep -c '^FAIL' "$out/$t.seed.log") failed of $(wc -l <"$out/$t.fods.txt")"
  s=$SECONDS
  if sshb "nix build --store '$BSTORE' $BOPTS --no-link --print-out-paths -L '$bi'" >"$out/$t.builder-build.log" 2>&1; then st=ok; else st=fail; fi
  rec "$t" builder-build "$st" $((SECONDS - s)) "${n:-0} derivations to build"
  [ "$st" = ok ] || continue
  paths=$(grep -E "^$STORE/" "$out/$t.builder-build.log" | tr '\n' ' ')
  # keep the tail of the build log only: a full bootstrap log is ~50 MB, over the notebook's git limit
  tail -n 300 "$out/$t.builder-build.log" >"$out/$t.builder-build.tail" && mv -f "$out/$t.builder-build.tail" "$out/$t.builder-build.log"
  # 2. builder: signed file:// cache with the lgspark store dir
  s=$SECONDS
  sshb "nix copy $BOPTS --from '$BSTORE' --to 'file://$S/cache?store=$STORE&compression=zstd&secret-key=$S/key.sec' $paths" >"$out/$t.copy.log" 2>&1 && st=ok || st=fail
  rec "$t" cache-copy "$st" $((SECONDS - s)) "cache $(sshb "du -sh $S/cache | cut -f1")"
  # 3. relay the cache to lgspark1 through this machine (lgspark1 cannot reach curiosity)
  s=$SECONDS
  sshb "tar -C $S/cache -cf - ." | sshh "tar -C $L/cache -xf -" && st=ok || st=fail
  rec "$t" relay "$st" $((SECONDS - s)) ""
  # 4. lgspark1: dry run (expect nothing to build), substitute, run natively
  sshh "$LENV; \$N build --dry-run '$li'" >"$out/$t.spark-dry.log" 2>&1 || true
  nb=$(grep -oE 'these [0-9]+ derivations? will be built' "$out/$t.spark-dry.log" | grep -oE '[0-9]+' | head -1 || true)
  nf=$(grep -oE 'these [0-9]+ paths? will be fetched' "$out/$t.spark-dry.log" | grep -oE '[0-9]+' | head -1 || true)
  rec "$t" spark-dry - - "${nb:-0} to build, ${nf:-0} to fetch"
  s=$SECONDS
  case $t in
    hello) run="\$N shell '$li' -c hello" ;;
    pydev) run="\$N develop 'path:$L/flakes/pydev-test' -c python -c 'import numpy, scipy, pandas, matplotlib; print(\"numpy\", numpy.__version__)'" ;;
    hm)    run="p=\$(\$N build --no-link --print-out-paths '$li') && ls \$p && test -x \$p/activate" ;;
  esac
  sshh "$LENV; $run" >"$out/$t.spark-run.log" 2>&1 && st=ok || st=fail
  rec "$t" spark-run "$st" $((SECONDS - s)) "$(tail -1 "$out/$t.spark-run.log" | cut -c1-80)"
done
column -t -s $'\t' "$tsv"
