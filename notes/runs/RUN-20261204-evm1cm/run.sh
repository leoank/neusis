#!/usr/bin/env bash
# EXP-20261204-evhv4d: the spark shell stub, tested under ~/.neusis-exp (never the real ~/.bashrc).
# From the repo root on rogue:  notes/runs/RUN-20261204-evm1cm/run.sh
# Needs the proot-termux setup on lgspark4 and lgspark5 (docs/lmb/compute.md). Writes out.txt
# and results.tsv here (or $YAJNA_RUN_DIR). Removes ~/.neusis-exp at the end; the store paths
# it built stay in each spark's store until its next GC.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
A=lgspark4 B=lgspark5 X=hex
NR='$HOME/.neusis-exp'                       # expanded on the remote side
log=$out/out.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
r() { s "$@" 2>&1 | tr -d '\r' | tee -a "$log"; }
# an interactive shell through a pty; the commands arrive on stdin as if typed
tty_() { local h=$1; shift; printf '%s\n' "$@" "exit" | timeout 600 ssh -tt -o BatchMode=yes "$h" \
  "NEUSIS_ROOT=$NR bash --rcfile $NR/bashrc -i" 2>&1 | tr -d '\r' | tee -a "$log"; }
sec() { echo "== $*" | tee -a "$log"; }

sec "inventory (read-only)"
for h in "$A" "$X"; do
  r "$h" 'echo "INV $(hostname -s) login-shell=$(getent passwd $USER | cut -d: -f7) bash=$BASH_VERSION"
    for f in .bashrc .bash_profile .bash_login .profile .zshrc .zprofile .zshenv .nix-profile .local/state/nix .neusis; do
      [ -e ~/$f ] || [ -L ~/$f ] && echo "INV $(hostname -s) has ~/$f"; done
    echo "INV $(hostname -s) dot-entries=$(ls -A ~ | grep -c "^\.")"'
done
r "$A" 'for f in .bashrc .bash_profile .profile; do [ -f ~/$f ] && grep -nE "^\s*(\.|source|case|exec|return|if|\[)" ~/$f | sed "s|^|RC ~/$f:|"; done; true'
s "$A" 'mkdir -p /ssd/kumar/shell-exp && ls -A ~ >/ssd/kumar/shell-exp/home-before'

sec "setup"
s "$A" "rm -rf $NR; mkdir -p $NR/bin $NR/lab"
rsync --chmod=u+w "$here/bashrc" "$A:.neusis-exp/"
rsync --chmod=u+wx "$here/bin/spark-shell" "$A:.neusis-exp/bin/"
rsync --chmod=u+w "$here/lab/flake.nix" "$A:.neusis-exp/lab/"
for h in "$A" "$B"; do
  r "$h" ". /cephfs/kumar/nix-tools/templates/spark-nix.sh
    z=\$(nix build --no-link --print-out-paths path:$NR/lab#zsh 2>/dev/null | tail -1)
    mkdir -p $NR/hosts/\$(hostname -s)/config/zsh && ln -sfn \"\$z\" $NR/hosts/\$(hostname -s)/zsh
    printf 'PROMPT=\"%%m%%# \"\n' >$NR/hosts/\$(hostname -s)/config/zsh/.zshrc
    echo \"SETUP \$(hostname -s) zsh=\$z\""
done

sec "H1/H2 interactive on each spark"
for h in "$A" "$B"; do
  tty_ "$h" \
    'echo "H1 $(hostname -s) shell=${ZSH_NAME:-bash} ${ZSH_VERSION:-} env=${NEUSIS_ENV-none} xdg-config=$XDG_CONFIG_HOME"' \
    'test -d /nix/store && echo "H1 $(hostname -s) nix-store-visible $(ls /nix/store | wc -l) entries"' \
    'echo "H1 $(hostname -s) $(nix --version)"' \
    'nix profile install "path:$NEUSIS_ROOT/lab#hello" >/dev/null 2>&1; echo "H2 $(hostname -s) install-rc=$?"' \
    'echo "H2 $(hostname -s) hello: $(hello)"' \
    'echo "H2 $(hostname -s) profile=$(readlink -f $XDG_STATE_HOME/nix/profile)"' \
    'echo "H2 $(hostname -s) nix-profile-in-home: $(ls -d ~/.nix-profile ~/.local/state/nix/profile 2>/dev/null | wc -l)"'
done

sec "H3 non-interactive on a spark, interactive on hex"
r "$A" "NEUSIS_ROOT=$NR bash -c '. $NR/bashrc; echo \"H3 \$(hostname -s) non-interactive returned, env=\${NEUSIS_ENV-none}\"'"
r "$A" "NEUSIS_ROOT=$NR BASH_ENV=$NR/bashrc bash -c 'echo \"H3 \$(hostname -s) BASH_ENV ok, env=\${NEUSIS_ENV-none}\"'"
tty_ "$X" 'echo "H3 $(hostname -s) shell=${ZSH_NAME:-bash} env=${NEUSIS_ENV-none}"'
r "$X" "TIMEFORMAT=%R; t0=\$( { time (for i in \$(seq 20); do bash --norc -i -c true; done) >/dev/null 2>&1; } 2>&1 )
  t1=\$( { time (for i in \$(seq 20); do NEUSIS_ROOT=$NR bash --rcfile $NR/bashrc -i -c true; done) >/dev/null 2>&1; } 2>&1 )
  echo \"H3 hex 20 interactive starts: without stub \${t0}s, with stub \${t1}s\""

sec "H4 disabled and broken"
s "$A" "touch $NR/hosts/lgspark4/disable"
tty_ "$A" 'echo "H4 disable: shell=${ZSH_NAME:-bash} env=${NEUSIS_ENV-none}"'
s "$A" "rm -f $NR/hosts/lgspark4/disable; mv $NR/hosts/lgspark4/zsh $NR/hosts/lgspark4/zsh.off; ln -s /nix/store/00000000000000000000000000000000-zsh-gone $NR/hosts/lgspark4/zsh"
tty_ "$A" 'echo "H4 broken: shell=${ZSH_NAME:-bash} env=${NEUSIS_ENV-none}"'
s "$A" "rm -f $NR/hosts/lgspark4/zsh; mv $NR/hosts/lgspark4/zsh.off $NR/hosts/lgspark4/zsh"

sec "top of ~ after"
r "$A" 'ls -A ~ >/ssd/kumar/shell-exp/home-after; echo "HOME new: $(comm -13 /ssd/kumar/shell-exp/home-before /ssd/kumar/shell-exp/home-after | tr "\n" " ")"; echo "HOME gone: $(comm -23 /ssd/kumar/shell-exp/home-before /ssd/kumar/shell-exp/home-after | tr "\n" " ")"'

sec "cleanup"
s "$A" "chmod -R u+w $NR 2>/dev/null; rm -rf $NR /ssd/kumar/shell-exp"
grep -E '^(INV|RC|SETUP|H[1-4]|HOME|neusis:) ' "$log" | sort -u >"$out/results.txt"
cat "$out/results.txt"
