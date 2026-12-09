#!/usr/bin/env bash
# EXP-20261209-jygrnc: can kumar's crontab on lgspark4, outside any login, run the launcher (H1),
# bring the home's services back with their secrets on /ssd after dinit stops (H2), and switch
# the home to a GitHub rev (H3)? From the repo root on rogue:
#   notes/runs/RUN-20261209-jyxab7/run.sh [rev]       (default: origin/main)
# Installs a prototype tick and a one-minute cron line on lgspark4 for the run, then removes
# both and restarts dinit through an ordinary `launcher services` (secrets back in /run/user).
# saarthi-node on lgspark4 is down for about a minute during H2.
# Writes out.txt, results.txt and tick.log here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
REV=${1:-$(git rev-parse origin/main)}
log=$out/out.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 lgspark4 "$@" 2>&1 | tr -d '\r' | sed 's/\.lmb\.internal//g'; }
sec() { echo "== $*" | tee -a "$log"; }
r() { echo "R $*" | tee -a "$log"; }
S=/ssd/kumar/.neusis L='~/.neusis/hosts/lgspark4/bin/launcher'
T=$S/bin/tick-exp TL=$S/log/tick-exp.log M=$S/tick-exp.mode

# wait until the tick log has a line matching $1 (at most $2 s)
waitfor() { local i; for ((i = 0; i < $2; i += 10)); do s "grep -q '$1' $TL" && return 0; sleep 10; done; return 1; }

sec "setup"
s "bash -s" <<EOS | tee -a "$log"
set -e
mkdir -p $S/bin $S/log
cat > $T <<'EOT'
#!/bin/bash
# EXP-20261209-jygrnc prototype tick, run by cron every minute; removed after the run
S=/ssd/kumar/.neusis
exec >>\$S/log/tick-exp.log 2>&1
read -r mode rev <\$S/tick-exp.mode 2>/dev/null || exit 0
[ -n "\$mode" ] || exit 0
: >\$S/tick-exp.mode
echo "== \$(date -Is) tick \$mode"
echo "env XDG_RUNTIME_DIR=\${XDG_RUNTIME_DIR-unset} HOME=\$HOME PATH=\$PATH https_proxy=\${https_proxy-unset} kumar-sessions=\$(loginctl list-sessions --no-legend | awk '\$3 == "kumar"' | wc -l) run-user=\$(test -d /run/user/\$(id -u) && echo yes || echo no)"
export XDG_RUNTIME_DIR=\$S/run   # the prototype's session-independent secrets dir
mkdir -p -m 0700 \$XDG_RUNTIME_DIR
L=\$HOME/.neusis/hosts/lgspark4/bin/launcher
case \$mode in
  probe) \$L -c 'nix --version' ;;
  services) \$L services ;;
  switch) \$L switch "github:leoank/neusis/\$rev" ;;
esac
echo "done \$mode rc=\$?"
EOT
chmod 0755 $T
crontab -l >$S/crontab.bak-\$(date +%F) 2>/dev/null || : >$S/crontab.bak-\$(date +%F)
{ cat $S/crontab.bak-\$(date +%F); echo "* * * * * $T # EXP-20261209-jygrnc"; } | crontab -
echo "cron lines: \$(crontab -l | grep -c EXP-20261209-jygrnc)"
EOS

sec "H1 probe"
s "echo probe >$M"
if waitfor 'done probe' 150; then r "h1 $(s "grep -A3 'tick probe' $TL | tr '\n' ' '" | cut -c1-600)"; else r "h1 no tick within 150 s"; fi

sec "H2 services after dinit stops"
r "h2 before: dinit pid $(s "cat $S/dinit.pid"), node pid $(s "pgrep -u kumar -f 'bin/saarthi-node' | head -1")"
s "$L -c 'neusis-services shutdown' >/dev/null 2>&1; sleep 3; kill -0 \$(cat $S/dinit.pid) 2>/dev/null && echo dinit still up || echo dinit down" | tee -a "$log"
t0=$(date +%s)
s "echo services >$M"
if waitfor 'done services' 150; then
  r "h2 tick done after $(( $(date +%s) - t0 )) s: $(s "grep -A4 'tick services' $TL | tr '\n' ' '" | cut -c1-600)"
  sleep 60
  r "h2 a minute later: dinit $(s "p=\$(cat $S/dinit.pid); kill -0 \$p 2>/dev/null && echo \$p alive || echo gone"), node $(s "pgrep -u kumar -f 'bin/saarthi-node' >/dev/null && echo running || echo absent")"
  r "h2 secrets: $(s "readlink $S/run/agenix; ls $S/run/agenix/ | tr '\n' ' '; stat -c %a $S/run")"
  r "h2 dinit: $(s "$L -c 'neusis-services list' 2>/dev/null | tr '\n' ' '")"
  r "h2 node log since: $(s "tail -4 $S/log/saarthi-node.log | cut -c1-160 | tr '\n' ' '")"
else r "h2 no tick within 150 s"; fi

sec "H3 switch $REV"
t0=$(date +%s)
s "echo switch $REV >$M"
if waitfor 'done switch' 900; then
  r "h3 took $(( $(date +%s) - t0 )) s: $(s "sed -n '/tick switch/,/done switch/p' $TL | grep -E '^(env|neusis|done|error)' | tr '\n' ' '" | cut -c1-600)"
  r "h3 generation: $(s "$L -c 'readlink -f ~/.local/state/nix/profiles/home-manager'" | tail -1 | cut -c1-80)"
else r "h3 no switch done within 900 s"; fi

sec "cleanup"
s "crontab -l | grep -v EXP-20261209-jygrnc | crontab -; rm -f $T $M; echo cron lines left: \$(crontab -l 2>/dev/null | grep -c EXP-20261209-jygrnc)" | tee -a "$log"
# back to the ordinary arrangement: dinit from a login's environment, secrets in /run/user
s "$L -c 'neusis-services shutdown' >/dev/null 2>&1; sleep 3; $L services; sleep 5; rm -rf $S/run; pgrep -u kumar -f 'bin/saarthi-node' >/dev/null && echo node running" | tee -a "$log"
s "cat $TL" >"$out/tick.log"
grep -E '^R ' "$log" >"$out/results.txt"
cat "$out/results.txt"
