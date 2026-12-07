#!/usr/bin/env bash
# EXP-20261207-h8n9nd: the swapped $HOME (ADR-0028) on lgspark4, under ~/.neusis-exp3. From the
# repo root on rogue:  notes/runs/RUN-20261207-h8qfpc/run.sh
# H1 a new top-level directory made inside the swap; H2 a signed push to a test cache on /flash
# with ~/.config/nix bound back; H3 the real home's dot entries (names only); H4 login cost.
# Writes out.txt and results.txt here (or $YAJNA_RUN_DIR). Removes the test root, the test cache
# and /ssd/kumar/swap-exp; the generation stays in lgspark4's store until its GC.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
A=lgspark4 X=hex
NR='$HOME/.neusis-exp3' W=/ssd/kumar/swap-exp C=/net/flash/flash/kumar/nix-cache-exp
log=$out/out.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
r() { s "$@" 2>&1 | tr -d '\r' | tee -a "$log"; }
sec() { echo "== $*" | tee -a "$log"; }
inside() { r "$A" "NEUSIS_ROOT=$NR $NR/bin/spark-shell -c $(printf %q "$*")"; }

sec "setup on lgspark4"
s "$A" "rm -rf $NR $W; mkdir -p $NR/bin $NR/lab $NR/hosts/lgspark4 $W && touch $W/marker"
rsync --chmod=u+w "$here/bashrc" "$A:.neusis-exp3/"
rsync --chmod=u+wx "$here/bin/spark-shell" "$A:.neusis-exp3/bin/"
rsync --chmod=u+w "$here"/lab/*.nix "$here/lab/flake.lock" "$A:.neusis-exp3/lab/"
s "$A" "mkdir -p $W/nixcmds && ln -f /ssd/kumar/proot-exp/bin/nix $W/nixcmds/nix && for c in nix-env nix-build nix-store nix-instantiate nix-collect-garbage nix-channel; do ln -sfn nix $W/nixcmds/\$c; done"
r "$A" ". /cephfs/kumar/nix-tools/templates/spark-nix.sh
  z=\$(nix build --no-link --print-out-paths \"path:$NR/lab#homeConfigurations.lgspark4.pkgs.zsh^out\" 2>/dev/null | tail -1); ln -sfn \"\$z\" $NR/hosts/lgspark4/zsh
  g=\$(nix build --no-link --print-out-paths \"path:$NR/lab#homeConfigurations.lgspark4.activationPackage\" 2>$W/build.log | tail -1); echo \$g >$W/gen; echo \"SETUP generation \${g##*/}\""
inside 'g=$(cat /ssd/kumar/swap-exp/gen); "$g/activate" >/ssd/kumar/swap-exp/activate.log 2>&1; echo "SETUP activate rc=$? shell-next=$(readlink -f ~/.nix-profile/bin/zsh | cut -c1-60)"'

sec "H1 a new top-level directory inside the swap"
inside 'mkdir ~/swaptest-new && echo x >~/swaptest-new/f && mkdir "$NEUSIS_ROOT/swaptest-in-bound" && echo "H1 inside: made ~/swaptest-new and \$NEUSIS_ROOT/swaptest-in-bound"'
r "$A" "echo \"H1 lgspark4 outside proot: ~/swaptest-new \$(test -e ~/swaptest-new && echo IN-REAL-HOME || echo absent), in-spark-home \$(test -e $NR/hosts/lgspark4/home/swaptest-new && echo yes || echo no), bound-dir \$(test -d $NR/swaptest-in-bound && echo visible || echo MISSING)\""
r "$X" "echo \"H1 hex: ~/swaptest-new \$(test -e ~/swaptest-new && echo IN-REAL-HOME || echo absent), bound-dir \$(test -d ~/.neusis-exp3/swaptest-in-bound && echo visible || echo MISSING)\""
inside 'echo "H1 next login: ~/swaptest-new $(test -e ~/swaptest-new/f && echo still-there || echo gone)"'

sec "H2 a signed push from inside the swap"
s "$A" "chmod -R u+w $C 2>/dev/null; rm -rf $C"
inside 'k=~/.config/nix/lmb-cache-1; echo "H2 key: sec $(test -r $k.sec && echo readable || echo MISSING) pub $(test -r $k.pub && echo readable || echo MISSING)"; p=$(dirname $(dirname $(readlink -f ~/.nix-profile/bin/hello))); nix copy --to "file:///net/flash/flash/kumar/nix-cache-exp?compression=zstd&secret-key=$k.sec" "$p" 2>/ssd/kumar/swap-exp/push.log; echo "H2 push rc=$? $(ls /net/flash/flash/kumar/nix-cache-exp/*.narinfo 2>/dev/null | wc -l) narinfos; hello signed: $(grep -c "^Sig: lmb-cache-1:" /net/flash/flash/kumar/nix-cache-exp/$(basename $p | cut -c1-32).narinfo 2>/dev/null)"'
r "$X" "echo \"H2 hex sees \$(ls $C/*.narinfo 2>/dev/null | wc -l) narinfos in the test cache\""
s "$A" "chmod -R u+w $C 2>/dev/null; rm -rf $C"

sec "H3 the real home's dot entries (names only)"
r "$A" 'echo "H3 real ~: $(ls -A ~ | grep "^\." | grep -vx ".neusis-exp3" | tr "\n" " ")"; echo "H3 real ~/.config: $(ls -A ~/.config | tr "\n" " ")"; echo "H3 real ~/.local: $(ls -A ~/.local 2>/dev/null | tr "\n" " ") share: $(ls -A ~/.local/share 2>/dev/null | tr "\n" " ")"'
inside 'echo "H3 inside ~: $(ls -A ~ | tr "\n" " ")"'

sec "H4 login cost, 10 interactive starts each"
r "$A" "TIMEFORMAT=%R
  t0=\$( { time (for i in \$(seq 10); do bash --norc -i -c true; done) >/dev/null 2>&1; } 2>&1 )
  t1=\$( { time (for i in \$(seq 10); do NEUSIS_ROOT=$NR $NR/bin/spark-shell -i -c true; done) >/dev/null 2>&1; } 2>&1 )
  t2=\$( { time (for i in \$(seq 10); do NEUSIS_ROOT=$NR $NR/bin/spark-shell -i -c 'cd ~/snap; ls >/dev/null'; done) >/dev/null 2>&1; } 2>&1 )
  echo \"H4 10 starts: plain bash \${t0}s, launcher+hm zsh \${t1}s, launcher+hm zsh+ls a bound dir \${t2}s\""

sec "what changed in the real home"
r "$A" "find ~ -maxdepth 4 -newer $W/marker -not -path \"\$HOME/.neusis-exp3*\" 2>/dev/null | sed \"s|^\$HOME|LEAK ~|\"; echo \"LEAK check done\""

sec "cleanup"
rsync -q "$A:$W/*.log" "$out/" 2>/dev/null
s "$A" "chmod -R u+w $NR 2>/dev/null; rm -rf $NR $W; chmod -R u+w $C 2>/dev/null; rm -rf $C"
grep -E '^(SETUP|H[1-4]|LEAK|neusis:) ' "$log" >"$out/results.txt"
cat "$out/results.txt"
