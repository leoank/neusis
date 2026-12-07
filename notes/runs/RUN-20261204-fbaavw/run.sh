#!/usr/bin/env bash
# EXP-20261204-fb3e1p: a stock home-manager home behind proot binds (layouts B and A) with an
# agenix dummy secret, on lgspark4, under ~/.neusis-exp2. From the repo root on rogue:
#   notes/runs/RUN-20261204-fbaavw/run.sh
# Makes a throwaway ed25519 key on lgspark4 (/ssd/kumar/.neusis-exp-key) and encrypts a random
# dummy secret to it here (only its sha256 is kept). Writes out.txt and results.txt here (or
# $YAJNA_RUN_DIR). Removes the test root, the key, the decrypted secret and the direnv layouts.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
A=lgspark4 X=hex
NR='$HOME/.neusis-exp2' K=/ssd/kumar/.neusis-exp-key W=/ssd/kumar/bind-exp
log=$out/out.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
r() { s "$@" 2>&1 | tr -d '\r' | tee -a "$log"; }
sec() { echo "== $*" | tee -a "$log"; }
inside() { local v=$1; shift; r "$A" "NEUSIS_VARIANT=$v NEUSIS_ROOT=$NR $NR/bin/spark-shell -c $(printf %q "$*")"; }
login() { local v=$1; shift; printf '%s\n' "$@" "exit" | timeout 900 ssh -tt -o BatchMode=yes "$A" \
  "NEUSIS_VARIANT=$v NEUSIS_ROOT=$NR bash --rcfile $NR/bashrc -i" 2>&1 | tr -d '\r' | tee -a "$log"; }

sec "key and dummy secret"
s "$A" "rm -rf $K; mkdir -m 700 $K && ssh-keygen -q -t ed25519 -N '' -C neusis-exp-throwaway -f $K/key && stat -c 'KEY %a %n' $K $K/key"  | tee -a "$log"
pub=$(s "$A" "cat $K/key.pub")
plain=$(head -c 24 /dev/urandom | base64)
want=$(printf %s "$plain" | shasum -a 256 | cut -c1-64)
printf %s "$plain" | nix run nixpkgs#age -- -r "$pub" -o "$here/lab/dummy.age"; unset plain
echo "KEY dummy sha256 $want" | tee -a "$log"

sec "evaluate here: the generation and its top-level names (for layout A)"
lab=path:$here/lab
nix eval --raw "$lab#homeConfigurations.lgspark4.activationPackage.drvPath" >/dev/null || { echo "EVAL failed" | tee -a "$log"; exit 1; }
top=$(nix eval --json "$lab#homeConfigurations.lgspark4.config.home.file" \
  --apply 'f: map (v: let t = v.target; u = if builtins.substring 0 2 t == "./" then builtins.substring 2 999 t else t; in builtins.head (builtins.split "/" u)) (builtins.filter (v: v.enable) (builtins.attrValues f))' \
  | tr -d '[]"' | tr ',' '\n' | sort -u | grep -vxE '|\.config|\.local|\.cache')
top=$(printf '%s\n.nix-profile\n' "$top" | sort -u)
echo "TOP $(tr '\n' ' ' <<<"$top")" | tee -a "$log"

sec "setup on lgspark4"
s "$A" "rm -rf $NR $W; mkdir -p $NR/bin/nixcmds $NR/lab $NR/proj-src $NR/hosts/lgspark4 $W"
rsync --chmod=u+w "$here/bashrc" "$A:.neusis-exp2/"
rsync --chmod=u+wx "$here/bin/spark-shell" "$A:.neusis-exp2/bin/"
rsync --chmod=u+w "$here"/lab/*.nix "$here/lab/flake.lock" "$here/lab/dummy.age" "$A:.neusis-exp2/lab/"
rsync --chmod=u+w "$here/proj/flake.nix" "$here/proj/.envrc" "$A:.neusis-exp2/proj-src/"
printf '%s\n' "$top" | s "$A" "cat >$NR/hosts/lgspark4/topfiles"
for h in "$A"; do s "$h" "mkdir -p $W/nixcmds && ln -f /ssd/kumar/proot-exp/bin/nix $W/nixcmds/nix && for c in nix-env nix-build nix-store nix-instantiate nix-collect-garbage nix-channel; do ln -sfn nix $W/nixcmds/\$c; done"; done   # hard link: HM resolves nix-env with readlink -m
r "$A" ". /cephfs/kumar/nix-tools/templates/spark-nix.sh
  z=\$(nix build --no-link --print-out-paths \"path:$NR/lab#homeConfigurations.lgspark4.pkgs.zsh^out\" 2>/dev/null | tail -1); ln -sfn \"\$z\" $NR/hosts/lgspark4/zsh
  t0=\$(date +%s); g=\$(nix build --no-link --print-out-paths \"path:$NR/lab#homeConfigurations.lgspark4.activationPackage\" 2>$W/build.log | tail -1); t1=\$(date +%s)
  echo \$g >$W/gen; echo \"SETUP zsh \$z; generation \${g##*/} built in \$((t1-t0))s\"; tail -2 $W/build.log | sed 's/^/SETUP log: /'"

variant() { # variant <B|A>
  local v=$1
  sec "layout $v"
  s "$A" "touch $W/marker-$v; rm -rf \$XDG_RUNTIME_DIR/agenix \$XDG_RUNTIME_DIR/agenix.d"
  inside "$v" 't0=$(date +%s); g=$(cat /ssd/kumar/bind-exp/gen); "$g/activate" >/ssd/kumar/bind-exp/activate-'"$v"'.log 2>&1; rc=$?; echo "'"$v"' activate rc=$rc $(( $(date +%s) - t0 ))s"; grep -iE "error|clobber|collision|warn" /ssd/kumar/bind-exp/activate-'"$v"'.log | head -4 | sed "s/^/'"$v"' activate: /"'
  login "$v" \
    'echo "'"$v"' login shell=$SHELL zsh=${ZSH_VERSION:-none} prompt=$(print -P "$PROMPT" 2>/dev/null)"' \
    'echo "'"$v"' zshrc=$(readlink ~/.zshrc | cut -c1-60) nix-profile=$(readlink ~/.nix-profile)"' \
    'echo "'"$v"' secret=$( [ "$(sha256sum < $XDG_RUNTIME_DIR/agenix/dummy 2>/dev/null | cut -c1-64)" = '"$want"' ] && echo matches || echo MISSING-or-WRONG) at $(readlink -f $XDG_RUNTIME_DIR/agenix 2>/dev/null)"' \
    'echo "'"$v"' shared: ssh-entries=$(ls ~/.ssh 2>/dev/null | wc -l) snap=$(test -d ~/snap && echo yes || echo no) real-cache-pub=$(test -e ~/.config/nix/lmb-cache-1.pub && echo visible || echo hidden)"' \
    'cp -r "$NEUSIS_ROOT/proj-src" "$NEUSIS_ROOT/proj-'"$v"'" && cd "$NEUSIS_ROOT/proj-'"$v"'" && direnv allow . 2>/dev/null; echo "'"$v"' direnv cowsay=$(direnv exec . cowsay moo 2>/dev/null | grep -c moo) dotdirenv=$(ls -a | grep -c "^\.direnv$")"; cd'
  r "$X" "echo \"$v real-home-on-hex: \$(ls -d ~/.zshrc ~/.zshenv ~/.nix-profile ~/.gitconfig 2>/dev/null | tr '\n' ' ')(none listed = clean)\""
  r "$A" "find ~ -maxdepth 4 -newer $W/marker-$v -not -path \"\$HOME/.neusis-exp*\" 2>/dev/null | sed \"s|^\$HOME|$v LEAK ~|\"; echo \"$v leak check done\""
  s "$A" "rsync -q $W/activate-$v.log $NR/ 2>/dev/null"
}
variant B
variant A

sec "cleanup"
rsync -q "$A:$W/*.log" "$out/" 2>/dev/null
s "$A" "chmod -R u+w $NR 2>/dev/null; rm -rf $NR $K $W \$XDG_RUNTIME_DIR/agenix \$XDG_RUNTIME_DIR/agenix.d /ssd/kumar/proot-exp/store-termux/cache/direnv"
grep -E '^(KEY|TOP|SETUP|EVAL|[AB] )' "$log" >"$out/results.txt"
cat "$out/results.txt"
