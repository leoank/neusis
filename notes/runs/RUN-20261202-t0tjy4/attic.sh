#!/usr/bin/env bash
# Runs ON a spark (nix in proot-termux) or IN a SLURM job (nix-user-chroot), as kumar:
# EXP-20261202-t0spmm. Copied next to lab/ by run.sh. Server host and port: $SRV, $PORT.
#   attic.sh server-start      write server.toml, make the token secret once, start atticd detached
#   attic.sh server-check      is atticd still running, and does it answer (from a new session)
#   attic.sh server-stop
#   attic.sh token             mint the admin token into ~/.config/attic/lmb-admin.token (0600)
#   attic.sh login             attic login + create and configure the cache lmb (idempotent)
#   attic.sh push <attr>       build it (cache.nixos.org only) and attic push its closure
#   attic.sh push-torch        attic push the PyTorch env built by RUN-20261202-paxmsn (lgspark4)
#   attic.sh sign-push <attr>  build, sign with lmb-cache-1, push, and show the narinfo's Sig lines
#   attic.sh fetch <attr>      fetch with attic + the public caches; where each path came from
#   attic.sh has <path>        does the attic cache hold this path (path-info against it)
#   attic.sh curl-nar <hash>   time a plain curl of that path's NAR (no nix, no proot), 3 times
set -uo pipefail
shopt -s nullglob
here=$(cd "$(dirname "$0")" && pwd)
SRV=${SRV:?server host} PORT=${PORT:-8399} U=http://$SRV:$PORT
A=/ssd/kumar/attic K=$HOME/.config/nix/lmb-cache-1 TOK=$HOME/.config/attic/lmb-admin.token
NP=github:nixos/nixpkgs/31ecbaca1bdefa45dffc409f0250bd8039ea0010
sys=$(uname -m)-linux; F=path:$here/lab#packages.$sys
if [ -n "${SLURM_JOB_ID:-}" ]; then
  T=/cephfs/$USER/nix-tools S=$SLURM_TMPDIR/nix-root
  mkdir -p "$S/.cache"; NIX=$T/nix; px=("$T/nix-user-chroot" "$S")
  export XDG_CACHE_HOME=$S/.cache NIX_USER_CONF_FILES=$S/.nix.conf NIX_SSL_CERT_FILE=/etc/pki/tls/certs/ca-bundle.crt
  SB=$'sandbox = true\nsandbox-fallback = false'
else
  E=/ssd/kumar/proot-exp R=/ssd/kumar/proot-exp/store-termux
  mkdir -p "$R/store" "$R/var/nix" "$R/cache" "$R/etc"
  NIX=$E/bin/nix px=("$E/bin/termux/bin/proot" -b "$R:/nix")
  export XDG_CACHE_HOME=$R/cache NIX_USER_CONF_FILES=$R/etc/nix.conf PROOT_TMP_DIR=$R
  SB='sandbox = false'
fi
id=$(hostname -s)${SLURM_JOB_ID:+-$SLURM_JOB_ID}
out=$here/out; mkdir -p "$out"; tsv=$out/$id.tsv
rec() { printf '%s\t%s\t%s\t%s\t%s\n' "$id" "$@" | tee -a "$tsv"; }
akey=$(cat "$here/attic.pub" 2>/dev/null)
conf() { export NIX_CONFIG="experimental-features = nix-command flakes
$SB
max-jobs = auto
store = local
substituters = $1
trusted-public-keys = cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY= cache.nixos-cuda.org:74DUi4Ye579gUqzH4ziL9IyiJBlDpMRn9MBN8oNan9M= $(cat "$K.pub") $akey"; }
conf "$U/lmb https://cache.nixos.org https://cache.nixos-cuda.org"
t() { local step=$1; shift; local s=$SECONDS
  if timeout 1800 "$@" >"$out/$id.$step.log" 2>&1; then st=ok; else st="fail($?)"; fi
  rec "$step" "$st" $((SECONDS - s)) "$(grep -v '^\s*$' "$out/$id.$step.log" | tail -1 | cut -c1-110)"; }
attic=("${px[@]}" "$NIX" shell "$NP#attic-client" -c attic)
outpath() { "${px[@]}" "$NIX" path-info "$F.$1" 2>/dev/null; }
build() { conf https://cache.nixos.org; t "build-$1" "${px[@]}" "$NIX" build --no-link --print-out-paths "$F.$1"
  conf "$U/lmb https://cache.nixos.org https://cache.nixos-cuda.org"; }

case ${1:?mode} in
  server-start)
    # ATTIC_DATA: where storage, db and config go (default $A); CHUNK: default | none | 1m (attempt 3);
    # COMP: zstd (default) | none (attempt 4)
    D=${ATTIC_DATA:-$A}; mkdir -p "$D/storage"
    case ${CHUNK:-default} in
      none) ch=$'nar-size-threshold = 0\nmin-size = 16384\navg-size = 65536\nmax-size = 262144' ;;
      1m)   ch=$'nar-size-threshold = 65536\nmin-size = 262144\navg-size = 1048576\nmax-size = 4194304' ;;
      *)    ch=$'nar-size-threshold = 65536\nmin-size = 16384\navg-size = 65536\nmax-size = 262144' ;;
    esac
    [ -f "$A/secret.env" ] || (umask 077; echo "ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64=$(openssl genrsa -traditional 4096 2>/dev/null | base64 -w0)" >"$A/secret.env")
    cat >"$D/server.toml" <<EOT
listen = "[::]:$PORT"
api-endpoint = "$U/"
[database]
url = "sqlite://$D/server.db?mode=rwc"
[storage]
type = "local"
path = "$D/storage"
[chunking]
$ch
[compression]
type = "${COMP:-zstd}"
[garbage-collection]
interval = "12 hours"
default-retention-period = "30 days"
EOT
    ss -ltn 2>/dev/null | grep -q ":$PORT " && { rec server-start "fail(port busy)" - -; exit 1; }
    ( set -a; . "$A/secret.env"; set +a; setsid nohup "$A/bin/atticd" -f "$D/server.toml" --mode monolithic >"$D/atticd.log" 2>&1 </dev/null & )
    for i in $(seq 30); do curl -s -o /dev/null "$U/" && break; sleep 1; done
    rec server-start "$(curl -s -o /dev/null -w '%{http_code}' "$U/")" - "chunking ${CHUNK:-default}, compression ${COMP:-zstd}, pid $(pgrep -u "$USER" -x atticd | tr '\n' ' ')rss $(ps -o rss= -C atticd | head -1) kB" ;;
  server-check)
    rec server-check - - "pid $(pgrep -u "$USER" -x atticd | tr '\n' ' '), http $(curl -s -o /dev/null -w '%{http_code}' "$U/"), rss $(ps -o rss= -C atticd | head -1) kB, cpu $(ps -o time= -C atticd | head -1), storage $(du -sh "$A/storage" | cut -f1)" ;;
  server-stop) D=${ATTIC_DATA:-$A}; pkill -u "$USER" -x atticd; sleep 1
    rec server-stop - - "storage $(du -sh "$D/storage" | cut -f1), $(find "$D/storage" -type f | wc -l) files, db $(du -sh "$D/server.db" | cut -f1)" ;;
  token)
    mkdir -p "$(dirname "$TOK")"
    ( set -a; . "$A/secret.env"; set +a; umask 077
      "$A/bin/atticadm" -f "$A/server.toml" make-token --sub kumar --validity '1y' \
        --pull 'lmb*' --push 'lmb*' --delete 'lmb*' --create-cache 'lmb*' --configure-cache 'lmb*' \
        --configure-cache-retention 'lmb*' --destroy-cache 'lmb*' >"$TOK" ) && rec token ok - "$(wc -c <"$TOK") bytes, mode $(stat -c %a "$TOK")" ;;
  login)
    t login "${attic[@]}" login lab "$U" "$(cat "$TOK")"
    t cache-create "${attic[@]}" cache create lmb
    t cache-public "${attic[@]}" cache configure lmb --public --upstream-cache-key-name cache.nixos.org-1 --upstream-cache-key-name cache.nixos-cuda.org
    "${attic[@]}" cache info lmb >"$out/$id.cache-info.log" 2>&1
    sed -n 's/.*Public Key: *//p' "$out/$id.cache-info.log" | tr -d ' ' >"$here/attic.pub"
    rec cache-info - - "$(tr '\n' ' ' <"$out/$id.cache-info.log" | cut -c1-200)" ;;
  push) a=${2:?attr}; build "$a"; p=$(outpath "$a")
    t "push-$a" "${attic[@]}" push lab:lmb "$p"
    rec "push-$a-summary" - - "closure $("${px[@]}" "$NIX" path-info -r "$p" | wc -l); $(grep -iE 'pushing|skipp|upstream|already' "$out/$id.push-$a.log" | head -3 | tr '\n' ' ' | cut -c1-160)" ;;
  push-torch) p=$("${px[@]}" "$NIX" path-info path:/ssd/kumar/proot-exp/cuda#torch 2>/dev/null)
    [ -n "$p" ] || { rec push-torch "fail(no torch env here)" - -; exit 1; }; echo "$p" >"$out/torch-path"
    t push-torch "${attic[@]}" push lab:lmb "$p"
    rec push-torch-summary - - "closure $("${px[@]}" "$NIX" path-info -r "$p" | wc -l); $(grep -iE 'pushing|skipp|upstream|already' "$out/$id.push-torch.log" | head -3 | tr '\n' ' ' | cut -c1-160)" ;;
  sign-push) a=${2:?attr}; build "$a"; p=$(outpath "$a")
    t "sign-$a" "${px[@]}" "$NIX" store sign -k "$K.sec" "$p"
    t "push-$a" "${attic[@]}" push lab:lmb "$p"
    h=$(basename "$p" | cut -c1-32)
    curl -s "$U/lmb/$h.narinfo" >"$out/$id.narinfo-$a.txt"
    rec "narinfo-$a" - - "$(grep '^Sig:' "$out/$id.narinfo-$a.txt" | cut -d: -f2 | tr '\n' ' ')" ;;
  fetch) a=${2:?attr}
    "${px[@]}" "$NIX" build --dry-run "$F.$a" >"$out/$id.dry-$a.log" 2>&1
    t "fetch-$a" "${px[@]}" "$NIX" build -L --no-link --print-out-paths "$F.$a"
    l=$out/$id.fetch-$a.log
    rec "from-$a" - - "attic $(grep -c "from '$U" "$l"), upstream $(grep -c "from 'https://" "$l"), built $(grep -c "^building '" "$l")" ;;
  curl-nar) h=${2:?hash}; url=$U/lmb/$(curl -s "$U/lmb/$h.narinfo" | sed -n 's/^URL: //p')
    for i in 1 2 3; do
      rec "curl-nar-$i" - - "$(curl -s -o /dev/null -w '%{size_download} %{time_total} %{speed_download}' "$url" | awk '{printf "%.0f MB in %.2f s = %.1f MB/s", $1/1e6, $2, $3/1e6}')"
    done ;;
  has) p=${2:?path}
    if "${px[@]}" "$NIX" path-info --store "$U/lmb" "$p" >/dev/null 2>&1; then r=yes; else r=no; fi
    rec has - - "$r: $(basename "$p")" ;;
esac
