#!/usr/bin/env bash
# Runs ON a spark (copied there by run.sh), as kumar: EXP-20261202-paxk6w.
#   cache.sh push            build lab#via-ceph under proot, sign it into the Ceph file cache
#   cache.sh daemon-wrapper  write the receiving end of the ssh route
#   cache.sh fetch           fetch lab#via-ceph from the Ceph cache (+ cache.nixos.org) and run it
#   cache.sh build-ssh       build lab#via-ssh under proot
#   cache.sh copy-ssh <host> copy it into <host>'s store over ssh (its nix runs inside proot)
#   cache.sh check-ssh <path> on the receiving host: is it valid, signed, and does it run
# Records results.tsv lines into $E/cache-out/<host>.tsv.
set -uo pipefail
E=/ssd/kumar/proot-exp
P=$E/bin/termux/bin/proot NIX=$E/bin/nix R=$E/store-termux
C=/cephfs/kumar/nix-cache            # the shared cache: plain files, written by one, read by all
K=$E/cache-key                       # signing key, local to the building spark
out=$E/cache-out; mkdir -p "$out"; tsv=$out/$(hostname -s).tsv
rec() { printf '%s\t%s\t%s\t%s\t%s\n' "$(hostname -s)" "$@" | tee -a "$tsv"; }
export XDG_CACHE_HOME=$R/cache NIX_USER_CONF_FILES=$R/etc/nix.conf PROOT_TMP_DIR=$R
pub=$(cat "$K.pub" 2>/dev/null || cat "$C/../nix-cache.pub" 2>/dev/null || true)
export NIX_CONFIG="experimental-features = nix-command flakes
sandbox = false
max-jobs = auto
store = local
substituters = file://$C https://cache.nixos.org
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= ${pub}"
mkdir -p "$R/store" "$R/var/nix" "$R/cache" "$R/etc"
px=("$P" -b "$R:/nix")
F=path:$E/lab
t() { local step=$1; shift; local s=$SECONDS
  if timeout 3600 "$@" >"$out/$(hostname -s).$step.log" 2>&1; then st=ok; else st="fail($?)"; fi
  rec "$step" "$st" $((SECONDS - s)) "$(tail -1 "$out/$(hostname -s).$step.log" | cut -c1-90)"; }

case ${1:?mode} in
  push)
    [ -f "$K.sec" ] || { (umask 077; "$NIX" key generate-secret --key-name spark-cache-1 >"$K.sec");
                          "$NIX" key convert-secret-to-public <"$K.sec" >"$K.pub"; }
    mkdir -p "$C"; cp -f "$K.pub" "$C/../nix-cache.pub"
    t build-ceph "${px[@]}" "$NIX" build --no-link --print-out-paths "$F#via-ceph"
    p=$(grep -E '^/nix/store/' "$out/$(hostname -s).build-ceph.log" | tail -1)
    t push-ceph "${px[@]}" "$NIX" copy --to "file://$C?compression=zstd&secret-key=$K.sec" "$p"
    rec cache-size - - "$(du -sh "$C" | cut -f1), $(find "$C" -type f | wc -l) files"
    ;;
  fetch)
    "${px[@]}" "$NIX" build --dry-run "$F#via-ceph" >"$out/$(hostname -s).dry-ceph.log" 2>&1
    rec dry-ceph - - "$(grep -oE 'these [0-9]+ (derivations? will be built|paths? will be fetched[^:]*)' "$out/$(hostname -s).dry-ceph.log" | tr '\n' ';')"
    t fetch-ceph "${px[@]}" "$NIX" build --no-link --print-out-paths "$F#via-ceph"
    p=$(grep -E '^/nix/store/' "$out/$(hostname -s).fetch-ceph.log" | tail -1)
    t run-ceph "${px[@]}" sh -c "$p/bin/hello-lab-ceph 2>/dev/null || $p/bin/hello; cat $p/share/built-on"
    t sigs-ceph "${px[@]}" "$NIX" path-info --sigs "$p"
    ;;
  build-ssh)
    t build-ssh "${px[@]}" "$NIX" build --no-link --print-out-paths "$F#via-ssh"
    ;;
  copy-ssh)
    h=${2:?host}
    p=$(grep -E '^/nix/store/' "$out/$(hostname -s).build-ssh.log" | tail -1)
    # the receiving end: nix's daemon protocol on stdio, inside proot over that host's store
    export NIX_SSHOPTS="-o StrictHostKeyChecking=accept-new -o BatchMode=yes"
    # the receiver accepts only signed paths (attempt 2): sign with the spark key it trusts
    t sign-ssh "${px[@]}" "$NIX" store sign -r -k "$K.sec" "$p"
    t copy-ssh "${px[@]}" "$NIX" copy --to "ssh-ng://$h?remote-program=$E/bin/nix-daemon-proot" "$p"
    echo "$p" >"$out/ssh-path"
    ;;
  daemon-wrapper)
    # what an ssh store runs on this host: nix daemon --stdio, inside proot over the local store
    cat >"$E/bin/nix-daemon-proot" <<EOS
#!/usr/bin/env bash
export XDG_CACHE_HOME=$R/cache NIX_USER_CONF_FILES=$R/etc/nix.conf PROOT_TMP_DIR=$R
# --force-trusted needs daemon-trust-override (attempt 1 failed without it)
export NIX_CONFIG=\$'experimental-features = nix-command flakes daemon-trust-override\nsandbox = false\nstore = local\ntrusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= ${pub}'
exec $P -b $R:/nix $NIX daemon --stdio --force-trusted
EOS
    chmod +x "$E/bin/nix-daemon-proot"; rec daemon-wrapper ok - - "$E/bin/nix-daemon-proot"
    ;;
  check-ssh)
    p=${2:?store path}
    t valid-ssh "${px[@]}" "$NIX" path-info --sigs "$p"
    t run-ssh "${px[@]}" sh -c "cat $p/share/built-on"
    ;;
esac
