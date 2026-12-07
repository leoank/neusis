#!/usr/bin/env bash
# EXP-20261204-ez0kmz: a standalone home-manager home per spark from the launcher, under
# ~/.neusis-exp (never the real ~/.bashrc or ~/.neusis). From the repo root on rogue:
#   notes/runs/RUN-20261204-ez1gfg/run.sh
# Needs the proot-termux setup on lgspark4 and lgspark5. Writes out.txt and results.txt here
# (or $YAJNA_RUN_DIR). Removes ~/.neusis-exp and the direnv layouts at the end; what it built
# stays in each spark's store until its next GC.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
A=lgspark4 B=lgspark5
NR='$HOME/.neusis-exp'                                # expanded on the remote side
log=$out/out.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
r() { s "$@" 2>&1 | tr -d '\r' | tee -a "$log"; }
sh_() { local h=$1; shift; r "$h" "NEUSIS_ROOT=$NR $NR/bin/spark-shell -c $(printf %q "$*")"; }   # a login zsh, one command
tty_() { local h=$1 cmd=$2; shift 2; printf '%s\n' "$@" "exit" | timeout 600 ssh -tt -o BatchMode=yes "$h" "$cmd" \
  2>&1 | tr -d '\r' | tee -a "$log"; }
sec() { echo "== $*" | tee -a "$log"; }

sec "H1 the shared-home assertion (evaluated here)"
lab=path:$here/lab
for a in homeConfigurations.lgspark4 homeConfigurations.lgspark5 leaky; do
  if e=$(nix eval --raw "$lab#$a.activationPackage.drvPath" 2>&1); then st=evaluates; else st="fails: $(grep -o 'shared home: .*' <<<"$e" | head -1)"; fi
  echo "H1 $a $st" | tee -a "$log"
done

sec "setup"
s "$A" "rm -rf $NR; mkdir -p $NR/bin/nixcmds $NR/lab $NR/proj-src /ssd/kumar/hm-exp && touch /ssd/kumar/hm-exp/marker"
s "$B" "mkdir -p /ssd/kumar/hm-exp"
rsync --chmod=u+w "$here/bashrc" "$A:.neusis-exp/"
rsync --chmod=u+wx "$here/bin/spark-shell" "$A:.neusis-exp/bin/"
rsync --chmod=u+w "$here"/lab/*.nix "$here/lab/flake.lock" "$A:.neusis-exp/lab/"
rsync --chmod=u+w "$here/proj/flake.nix" "$here/proj/.envrc" "$A:.neusis-exp/proj-src/"
for h in "$A" "$B"; do s "$h" "mkdir -p /ssd/kumar/hm-exp/nixcmds && ln -f /ssd/kumar/proot-exp/bin/nix /ssd/kumar/hm-exp/nixcmds/nix && for c in nix-env nix-build nix-store nix-instantiate nix-collect-garbage nix-channel; do ln -sfn nix /ssd/kumar/hm-exp/nixcmds/\$c; done"; done   # hard link: HM resolves nix-env with readlink -m
for h in "$A" "$B"; do     # the bootstrap zsh, as in EXP-20261204-evhv4d
  r "$h" ". /cephfs/kumar/nix-tools/templates/spark-nix.sh
    z=\$(nix build --no-link --print-out-paths \"path:$NR/lab#homeConfigurations.lgspark4.pkgs.zsh^out\" 2>/dev/null | tail -1)
    mkdir -p $NR/hosts/\$(hostname -s) && ln -sfn \"\$z\" $NR/hosts/\$(hostname -s)/zsh && echo \"SETUP \$(hostname -s) bootstrap zsh \$z\""
done

activate() { # activate <host> <tag>: build and run this host's activation package, timed
  sh_ "$1" 't0=$(date +%s); p=$(nix build --no-link --print-out-paths "path:$NEUSIS_ROOT/lab#homeConfigurations.$(hostname -s).activationPackage" 2>/ssd/kumar/hm-exp/build-'"$2"'.log | tail -1); t1=$(date +%s); "$p/activate" >/ssd/kumar/hm-exp/activate-'"$2"'.log 2>&1; rc=$?; t2=$(date +%s); echo "H2 '"$2"' $(hostname -s) build $((t1-t0))s activate $((t2-t1))s rc=$rc gen=${p##*/}"; tail -3 /ssd/kumar/hm-exp/activate-'"$2"'.log | sed "s/^/H2 '"$2"' log: /"'
}

sec "H2 build and activate on lgspark4, then log in"
activate "$A" first
tty_ "$A" "NEUSIS_ROOT=$NR bash --rcfile $NR/bashrc -i" \
  'echo "H2 login $(hostname -s) shell=$SHELL"' \
  'echo "H2 login $(hostname -s) prompt=$(print -P "$PROMPT")"' \
  'echo "H2 login $(hostname -s) session-vars=${__HM_SESS_VARS_SOURCED-unset} git-config=$(git config --show-origin --get-regexp "^init|^user" 2>/dev/null | head -1 | cut -c1-80)"' \
  'echo "H2 login $(hostname -s) tools: $(command -v hello rg direnv | tr "\n" " ")"'

sec "H3 per-spark generations, the switch loop"
activate "$B" first
activate "$A" again
r "$A" "for h in lgspark4 lgspark5; do echo \"H3 \$h profile -> \$(readlink $NR/hosts/\$h/state/nix/profile) hm-gens: \$(ls $NR/hosts/\$h/state/nix/profiles 2>/dev/null | tr '\n' ' ')\"; done"

sec "H4 direnv in a project on NFS"
sh_ "$A" 'cp -r "$NEUSIS_ROOT/proj-src" "$NEUSIS_ROOT/proj" && cd "$NEUSIS_ROOT/proj" && direnv allow . && t0=$(date +%s) && o=$(direnv exec . cowsay moo 2>/ssd/kumar/hm-exp/direnv1.log | grep -c moo); t1=$(date +%s); o2=$(direnv exec . cowsay moo 2>/ssd/kumar/hm-exp/direnv2.log | grep -c moo); t2=$(date +%s); echo "H4 $(hostname -s) cowsay first=$o ($((t1-t0))s) again=$o2 ($((t2-t1))s) dotdirenv-in-project=$(ls -a | grep -c "^\.direnv$") layouts=$(ls "$XDG_CACHE_HOME/direnv/layouts" 2>/dev/null | wc -l)"; tail -2 /ssd/kumar/hm-exp/direnv1.log | sed "s/^/H4 log: /"'

sec "H5 the real login chain under a scratch HOME"
s "$A" "F=$NR/fakehome; mkdir -p \$F && cp ~/.profile ~/.bashrc \$F/ && printf '\n# neusis spark stub (test)\n[ -r \"\$NEUSIS_ROOT/bashrc\" ] && . \"\$NEUSIS_ROOT/bashrc\"\n' >>\$F/.bashrc"
tty_ "$A" "env HOME=$NR/fakehome NEUSIS_ROOT=$NR bash -l" \
  'echo "H5 $(hostname -s) shell=${ZSH_NAME:-bash} env=${NEUSIS_ENV-none} prompt=$(print -P "$PROMPT" 2>/dev/null)"'

sec "what changed in ~ outside the test root"
r "$A" 'find ~ -maxdepth 4 -newer /ssd/kumar/hm-exp/marker -not -path "$HOME/.neusis-exp*" 2>/dev/null | sed "s|^$HOME|LEAK ~|"; echo "LEAK check done"'

sec "cleanup"
s "$A" "chmod -R u+w $NR 2>/dev/null; rm -rf $NR /ssd/kumar/proot-exp/store-termux/cache/direnv"
rsync -q "$A:/ssd/kumar/hm-exp/*.log" "$out/" 2>/dev/null
s "$A" "rm -rf /ssd/kumar/hm-exp"; s "$B" "rm -rf /ssd/kumar/hm-exp"
grep -E '^(H[1-5]|SETUP|LEAK|neusis:) ' "$log" >"$out/results.txt"
cat "$out/results.txt"
