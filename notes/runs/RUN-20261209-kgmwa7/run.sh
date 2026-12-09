#!/usr/bin/env bash
# EXP-20261209-jygrnc, the built version on lgspark4: `launcher tick` from cron, secrets in
# /ssd/kumar/.neusis/agenix, the services restarted when their secrets change, and the signed
# deploy/canary follow. From the repo root on rogue, with the change in the working tree:
#   notes/runs/RUN-20261209-kgmwa7/run.sh
# 1. switch lgspark4 to the working tree (path:), its update state preset to canary's current
#    head so the first tick does not switch back to the older canary
# 2. the crontab line, where the secrets are, what dinit was started with, the node's log
# 3. dinit shut down (a reboot's stand-in): the next tick starts it again
# 4. the tick's signature check, by hand with the launcher's own git and allowed-signers file:
#    canary's head (signed by ank) passes, the repo's root commit (unsigned) fails
# 5. the tick log stays quiet when there is nothing to do
# Leaves lgspark4 on the working tree's home with its cron line: the arrangement wanted, until
# canary carries this change and the tick switches to it. Writes out.txt and results.txt here.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/out.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 lgspark4 "$@" 2>&1 | tr -d '\r' | sed -E 's/\.lmb\.internal//g; s/ips=[0-9a-f.:,]+/ips=<tailnet addresses>/g'; }
sec() { echo "== $*" | tee -a "$log"; }
r() { echo "R $*" | tee -a "$log"; }
S=/ssd/kumar/.neusis SRC=/ssd/kumar/neusis-src L='~/.neusis/hosts/lgspark4/bin/launcher'
CANARY=$(git -C "$repo" ls-remote origin refs/heads/deploy/canary | cut -f1)
ROOT=$(git -C "$repo" rev-list --max-parents=0 HEAD | head -1)

sec "1 switch lgspark4 to the working tree"
r "base commit $(git -C "$repo" rev-parse --short HEAD), changed files $(git -C "$repo" status --short | grep -c '^ M')"
tar=$(mktemp "${TMPDIR:-/tmp}/neusis-src.XXXXXX")
(cd "$repo" && git ls-files -z | tar --null -T - -cf "$tar")
scp -q -o BatchMode=yes "$tar" lgspark4:/ssd/kumar/neusis-src.tar; rm -f "$tar"
s "rm -rf $SRC && mkdir -p $SRC && tar -xf /ssd/kumar/neusis-src.tar -C $SRC && rm -f /ssd/kumar/neusis-src.tar; echo $CANARY >$S/update.seen; echo copied" | tee -a "$log"
t0=$(date +%s)
s "$L switch path:$SRC" >"$out/switch.txt"
r "switch exit-lines: $(grep -E '^neusis:' "$out/switch.txt" | tr '\n' ' ') in $(( $(date +%s) - t0 )) s"

sec "2 after the switch"
r "cron: $(s "crontab -l | grep -F '# neusis-tick'")"
r "secrets: $(s "readlink $S/agenix; ls $S/agenix/ | tr '\n' ' '; stat -c %a $S/agenix.d")"
r "dinit.dir: $(s "cat $S/dinit.dir" | sed -E 's#/nix/store/[a-z0-9]{32}-#…-#g')"
sleep 5
r "node: $(s "grep -E 'registered with the hub|on the tailnet' $S/log/saarthi-node.log | tail -1 | cut -c1-140")"

sec "3 dinit down, the tick restarts it"
s "$L -c 'neusis-services shutdown' >/dev/null 2>&1; sleep 2; kill -0 \$(cat $S/dinit.pid) 2>/dev/null && echo up || echo down" | tee -a "$log"
t0=$(date +%s); up=
for ((i = 0; i < 150; i += 5)); do
  p=$(s "p=\$(cat $S/dinit.pid 2>/dev/null); [ -n \"\$p\" ] && grep -qa /bin/dinit /proc/\$p/cmdline 2>/dev/null && echo \$p")
  [ -n "$p" ] && { up=$p; break; }; sleep 5
done
r "dinit back after $(( $(date +%s) - t0 )) s: pid ${up:-none}; started by cron: $(s "ps -o ppid= -p ${up:-1} | xargs -r ps -o comm= -p")"
sleep 20
r "services: $(s "$L -c 'neusis-services list' 2>/dev/null | tr '\n' ' '")"
r "node: $(s "grep -E 'registered with the hub' $S/log/saarthi-node.log | tail -1 | cut -c1-120")"

sec "4 signature check"
s "cat >$S/verify-exp.sh" <<'EOS'
# RUN-20261209-kgmwa7: the tick's signature check by hand, inside the home
l=/lmb/home/kumar/.neusis/hosts/lgspark4/bin/launcher
git=$(grep -oE '/nix/store/[a-z0-9]+-git-[^/]+/bin/git' $l | head -1)
sig=$(grep -oE '/nix/store/[a-z0-9]+-neusis-allowed-signers' $l | head -1)
kg=$(grep -oE '/nix/store/[a-z0-9]+-openssh-[^/]+/bin/ssh-keygen' $l | head -1)
echo "signers: $(cut -d' ' -f1 $sig | tr '\n' ' ')"
g=$(mktemp -d); $git init -q --bare $g
for c in "$@"; do
  $git -C $g fetch -q --depth 1 https://github.com/leoank/neusis.git $c &&
    $git -C $g -c gpg.ssh.allowedSignersFile=$sig -c gpg.ssh.program=$kg verify-commit $c >/dev/null 2>&1
  echo "verify $(echo $c | cut -c1-7) rc=$?"
done
rm -rf $g
EOS
s "$L -c 'sh $S/verify-exp.sh $CANARY $ROOT'; rm -f $S/verify-exp.sh" | grep -v '^neusis:' | tee -a "$log"
r "verify canary ${CANARY:0:7} and root ${ROOT:0:7}: $(grep -E '^verify' "$log" | tr '\n' ' ')"

sec "5 quiet ticks"
sleep 130
r "tick.log: $(s "wc -l <$S/log/tick.log; tail -3 $S/log/tick.log | cut -c1-140 | tr '\n' ' '")"
r "update.seen: $(s "cat $S/update.seen" | cut -c1-7)"

s "rm -rf $SRC; echo source removed" | tee -a "$log"
grep -E '^R ' "$log" >"$out/results.txt"
cat "$out/results.txt"
