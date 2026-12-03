#!/usr/bin/env bash
# EXP-20261202-t0spmm: attic as an unprivileged server on a spark. From the repo root on rogue:
#   SRV=lgspark5 notes/runs/RUN-20261202-t0tjy4/run.sh
# Needs proot-termux on lgspark1/4/5 (RUN-20261202-p70j5h), the PyTorch env on lgspark4
# (RUN-20261202-paxmsn), the SLURM tools on Ceph (RUN-20261202-pgkws3) and lmb-cache-1 in
# ~/.config/nix (RUN-20261202-rae3w2). Builds the server bundle (bins/), writes lab/salt, copies
# everything out, runs the steps below in order, stops atticd, and fetches out/ here.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}/out; mkdir -p "$out"
SRV=${SRV:-lgspark5} E=/ssd/kumar/attic-exp T=/cephfs/kumar/nix-tools/attic-exp A=/ssd/kumar/attic
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
on() { local h=$1; shift; s "$h" "SRV=$SRV $E/attic.sh $*"; }
if [ "${ONLY:-}" = chunks ]; then  # attempt 3: the same big path served with other chunk sizes
  rsync --chmod=u+wx "$here/attic.sh" "$SRV:$E/"; rsync --chmod=u+wx "$here/attic.sh" lgspark1:$E/
  h=$(grep -E '^/nix/store/' "$out/$SRV.build-big.log" | tail -1 | cut -c12-43)
  # VARIANTS: chunking[/compression] pairs; attempt 3 ran "none 1m", attempt 4 "default/none none/none"
  for v in ${VARIANTS:-none 1m}; do
    c=${v%/*} z=zstd; [ "$v" != "$c" ] && z=${v#*/}; c=$c; tag=${v//\//-}
    d=/ssd/kumar/attic-chunk-$tag
    s "$SRV" "rm -rf $d; ATTIC_DATA=$d CHUNK=$c COMP=$z SRV=$SRV $E/attic.sh server-start && SRV=$SRV $E/attic.sh login && SRV=$SRV $E/attic.sh push big"
    for host in "$SRV" lgspark1; do on "$host" curl-nar "$h"; done
    s hex "U=http://$SRV:8399/lmb; n=\$(curl -s \$U/$h.narinfo | sed -n 's/^URL: //p'); for i in 1 2 3; do curl -s -o /dev/null -w \"hex\tcurl-nar-$tag-\$i\t-\t-\t%{size_download} B in %{time_total} s = %{speed_download} B/s\n\" \$U/\$n; done" | tee -a "$out/hex.tsv"
    s "$SRV" "ATTIC_DATA=$d SRV=$SRV $E/attic.sh server-stop; rm -rf $d"
  done
  for host in "$SRV" lgspark1; do rsync -r "$host:$E/out/" "$out/"; done
  exit 0
fi
if [ "${ONLY:-}" = speed ]; then   # attempt 2: plain HTTP speed of the stored big NAR, nothing rebuilt
  rsync --chmod=u+wx "$here/attic.sh" "$SRV:$E/"; rsync --chmod=u+wx "$here/attic.sh" lgspark1:$E/
  h=$(grep -E '^/nix/store/' "$out/$SRV.build-big.log" | tail -1 | cut -c12-43)   # the output, not the .drv (attempt 2a took the .drv)
  on "$SRV" server-start
  for host in "$SRV" lgspark1; do on "$host" curl-nar "$h"; done
  # hex has no proot setup: plain curl there (attic.sh would make spark dirs on its /ssd)
  s hex "U=http://$SRV:8399/lmb; n=\$(curl -s \$U/$h.narinfo | sed -n 's/^URL: //p'); for i in 1 2 3; do curl -s -o /dev/null -w \"hex\tcurl-nar-\$i\t-\t-\t%{size_download} B in %{time_total} s = %{speed_download} B/s\n\" \$U/\$n; done" | tee "$out/hex.tsv"
  on "$SRV" server-stop
  for host in "$SRV" lgspark1; do rsync -r "$host:$E/out/" "$out/"; done
  exit 0
fi
date +%s >"$here/lab/salt"; echo "salt $(cat "$here/lab/salt"), server $SRV"
bundle=$(nix build --no-link --print-out-paths "path:$here/bins#packages.aarch64-linux.attic-server")
for h in lgspark5 lgspark4 lgspark1; do
  s "$h" "rm -rf $E && mkdir -p $E/lab"
  rsync --chmod=u+w "$here/lab/flake.nix" "$here/lab/flake.lock" "$here/lab/salt" "$h:$E/lab/"
  rsync --chmod=u+wx "$here/attic.sh" "$h:$E/"
done
s hex "rm -rf $T && mkdir -p $T/lab"
rsync --chmod=u+w "$here/lab/flake.nix" "$here/lab/flake.lock" "$here/lab/salt" "hex:$T/lab/"
rsync --chmod=u+wx "$here/attic.sh" "hex:$T/"
s "$SRV" "mkdir -p $A"; rsync -rL --chmod=u+w "$bundle/" "$SRV:$A/"; s "$SRV" "chmod +x $A/bin/*"

echo "== H1 server"
on "$SRV" server-start
on "$SRV" server-check                       # a new ssh session: did it outlive the first?
on "$SRV" token
on "$SRV" login
rsync "$SRV:$E/attic.pub" "$out/attic.pub"
for h in lgspark4 lgspark1; do rsync "$out/attic.pub" "$h:$E/"; done; rsync "$out/attic.pub" "hex:$T/"
echo "== H2/H4 pushes"
on "$SRV" push hello-lab
on "$SRV" push big
on "$SRV" sign-push signed
on lgspark4 push-torch
tp=$(s lgspark4 "cat $E/out/torch-path")
echo "== H3/H5 consumers"
on lgspark1 fetch hello-lab
on lgspark1 fetch big
on lgspark1 has "$tp"
on lgspark1 has /nix/store/ffymvvplsvz5lpbfp31kbmjrm35pyzr5-cuda13.5-cudnn-9.28.1.4-lib
s hex "srun -p cpu -n 1 -c 4 --mem=8G -t 30 -J attic-a bash -c 'SRV=$SRV $T/attic.sh push hello-lab; hostname -s >$T/out/node-a'"
na=$(s hex "cat $T/out/node-a")
s hex "srun -p cpu -n 1 -c 4 --mem=8G -t 30 -x $na -J attic-b env SRV=$SRV $T/attic.sh fetch hello-lab"
on "$SRV" server-check
on "$SRV" server-stop
for h in lgspark5 lgspark4 lgspark1; do rsync -r "$h:$E/out/" "$out/"; done
rsync -r "hex:$T/out/" "$out/"
cat "$out"/*.tsv | column -t -s $'\t'
