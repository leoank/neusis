#!/usr/bin/env bash
# EXP-20261209-jygrnc, H3 again: run.sh's switch from cron failed in activation ("USER: unbound
# variable"; cron sets LOGNAME and HOME, not USER). The same cron tick, exporting USER first.
#   notes/runs/RUN-20261209-jyxab7/followup.sh [rev]   (default: origin/main)
# Writes followup.txt and appends to results.txt here (or $YAJNA_RUN_DIR); removes the cron line.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
REV=${1:-$(git rev-parse origin/main)}
log=$out/followup.txt; : >"$log"
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 lgspark4 "$@" 2>&1 | tr -d '\r' | sed 's/\.lmb\.internal//g'; }
r() { echo "R $*" | tee -a "$log"; }
S=/ssd/kumar/.neusis T=/ssd/kumar/.neusis/bin/tick-exp TL=/ssd/kumar/.neusis/log/tick-exp2.log
s "bash -s" <<EOS
cat > $T <<'EOT'
#!/bin/bash
exec >>$TL 2>&1
[ -s $S/tick-exp.mode ] || exit 0
read -r mode rev <$S/tick-exp.mode; : >$S/tick-exp.mode
echo "== \$(date -Is) tick \$mode USER=\${USER-unset} LOGNAME=\${LOGNAME-unset}"
export USER=\${USER:-\$(id -un)}
\$HOME/.neusis/hosts/lgspark4/bin/launcher switch "github:leoank/neusis/\$rev"
echo "done \$mode rc=\$?"
EOT
chmod 0755 $T
{ crontab -l 2>/dev/null; echo "* * * * * $T # EXP-20261209-jygrnc"; } | crontab -
echo "switch $REV" >$S/tick-exp.mode
EOS
t0=$(date +%s)
for ((i = 0; i < 900; i += 10)); do s "grep -q 'done switch' $TL" && break; sleep 10; done
r "followup h3 took $(( $(date +%s) - t0 )) s: $(s "grep -E '^(==|neusis|done)|error|unbound' $TL | tr '\n' ' '" | cut -c1-600)"
r "followup h3 node after: $(s "pgrep -u kumar -f bin/saarthi-node >/dev/null && echo running || echo absent")"
s "crontab -l | grep -v EXP-20261209-jygrnc | crontab -; rm -f $T $S/tick-exp.mode; echo cron lines left: \$(crontab -l 2>/dev/null | grep -c EXP-20261209-jygrnc)" | tee -a "$log"
s "cat $TL; rm -f $TL" >>"$log"
grep -E '^R ' "$log" >>"$out/results.txt"
