#!/usr/bin/env bash
# EXP-20261207-h8n9nd, H4 attempt 2: run.sh's timing line printed nothing (nested quoting).
# Sets the swap up again on lgspark4 as run.sh does, times the starts with the remote part sent
# as a script on stdin, then removes it all. Appends to followup.txt here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}
A=lgspark4 NR='$HOME/.neusis-exp3' W=/ssd/kumar/swap-exp
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
s "$A" "rm -rf $NR $W; mkdir -p $NR/bin $NR/lab $NR/hosts/lgspark4 $W"
rsync --chmod=u+wx "$here/bin/spark-shell" "$A:.neusis-exp3/bin/"
rsync --chmod=u+w "$here"/lab/*.nix "$here/lab/flake.lock" "$A:.neusis-exp3/lab/"
s "$A" bash -s <<'EOF' 2>&1 | tr -d '\r' | sed 's/\.lmb\.internal//g' | tee "$out/followup.txt"
set -u
NR=$HOME/.neusis-exp3 W=/ssd/kumar/swap-exp
mkdir -p $W/nixcmds && ln -f /ssd/kumar/proot-exp/bin/nix $W/nixcmds/nix
for c in nix-env nix-build nix-store; do ln -sfn nix $W/nixcmds/$c; done
. /cephfs/kumar/nix-tools/templates/spark-nix.sh
z=$(nix build --no-link --print-out-paths "path:$NR/lab#homeConfigurations.lgspark4.pkgs.zsh^out" 2>/dev/null | tail -1); ln -sfn "$z" $NR/hosts/lgspark4/zsh
g=$(nix build --no-link --print-out-paths "path:$NR/lab#homeConfigurations.lgspark4.activationPackage" 2>/dev/null | tail -1)
NEUSIS_ROOT=$NR $NR/bin/spark-shell -c "$g/activate >/dev/null 2>&1; echo H4 activate rc=\$?"
t() { local s e; s=$(date +%s.%N); for i in 1 2 3 4 5 6 7 8 9 10; do "$@" >/dev/null 2>&1; done; e=$(date +%s.%N); echo "scale=3; ($e - $s) / 10" | bc; }
NEUSIS_ROOT=$NR $NR/bin/spark-shell -i -c true >/dev/null 2>&1   # warm
echo "H4 per start, mean of 10: plain bash $(t bash --norc -i -c true)s; launcher into hm zsh $(t env NEUSIS_ROOT=$NR $NR/bin/spark-shell -i -c true)s; same plus ls of a bound dir $(t env NEUSIS_ROOT=$NR $NR/bin/spark-shell -i -c 'ls ~/snap')s; bash with the real ~/.bashrc $(t bash -i -c true)s"
chmod -R u+w $NR 2>/dev/null; rm -rf $NR $W
EOF
