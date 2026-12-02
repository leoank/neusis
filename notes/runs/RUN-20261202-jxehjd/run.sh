#!/usr/bin/env bash
# EXP-20261202-jvnbjz: proot variants on lgspark1 with the store on local disk (/ssd).
# From the repo root on a machine with ssh to lgspark1 and an aarch64-linux builder:
#   notes/runs/RUN-20261202-jxehjd/run.sh [variant...]   (default: 5_4 5_4-noseccomp 5_5 termux)
# Builds the binaries (bins/flake.nix), copies them and the report's test flakes to
# /ssd/kumar/proot-exp on lgspark1, runs remote.sh there detached (it survives a dropped ssh),
# waits for it, and fetches results.tsv and the logs into this directory (or $YAJNA_RUN_DIR).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
out=${YAJNA_RUN_DIR:-$here}
H=${SPARK:-lgspark1}
E=/ssd/kumar/proot-exp
ssh_() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$H" "$@"; }

b() { nix build --no-link --print-out-paths "path:$here/bins#packages.aarch64-linux.$1" | grep -v -- '-man$\|-doc$'; }
p54=$(b proot-5_4); p55=$(b proot-5_5); pt=$(b proot-termux); nx=$(b nix)

ssh_ "mkdir -p $E/bin/5_4 $E/bin/5_5 $E/bin/termux $E/flakes $E/out && rm -f $E/out/DONE"
# --chmod: store copies are read-only and would block the next run's overwrite
rsync -rL --chmod=u+w "$p54/bin/proot" "$H:$E/bin/5_4/"
rsync -rL --chmod=u+w "$p55/" "$H:$E/bin/5_5/"
rsync -rL --chmod=u+w "$pt/" "$H:$E/bin/termux/"
rsync -L --chmod=u+w "$nx/bin/nix" "$H:$E/bin/nix"
rsync -r --chmod=u+w "$here/pydev-test" "$here/hm-test" "$H:$E/flakes/"
rsync --chmod=u+wx "$here/remote.sh" "$H:$E/remote.sh"

ssh_ "cd $E && setsid nohup ./remote.sh $* >$E/out/remote.log 2>&1 </dev/null &"
echo "started on $H; waiting for $E/out/DONE"
until ssh_ "test -e $E/out/DONE" 2>/dev/null; do sleep 60; done
rsync -r "$H:$E/out/" "$out/out/"
column -t -s $'\t' "$out/out/results.tsv"
