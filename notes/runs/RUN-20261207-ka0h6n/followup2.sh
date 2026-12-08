#!/usr/bin/env bash
# EXP-20261207-k9yf4e follow-up 2: run.sh's no-session window was not empty. Its killed ssh
# session stayed `active` while its `sleep 600` ran (sshd keeps a session while the command
# runs), so the user manager never stopped. Here one session starts a setsid heartbeat and
# dinit (inside proot), checks it is kumar's only session, and logs out. WAIT seconds later a new
# session looks at the heartbeats, every other session's state, and whether the real user
# manager restarted. Appends followup2.txt here (or $YAJNA_RUN_DIR); removes /ssd/kumar/sup-exp3.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}
A=lgspark4 W=/ssd/kumar/sup-exp3 WAIT=${WAIT:-150}
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 -o ControlMaster=no -o ControlPath=none "$@"; }
f() { tr -d '\r' | sed 's/\.lmb\.internal//g' | tee -a "$out/followup2.txt"; }
: >"$out/followup2.txt"
s "$A" "rm -rf $W; mkdir -p $W/lab $W/dinit.d"
rsync -q --chmod=u+w "$here/lab/flake.nix" "$here/lab/flake.lock" "$A:$W/lab/"

s "$A" bash -s <<'EOF' 2>&1 | f
W=/ssd/kumar/sup-exp3 E=/ssd/kumar/proot-exp; R=$E/store-termux P=$E/bin/termux/bin/proot
export PROOT_TMP_DIR=$R
. /cephfs/kumar/nix-tools/templates/spark-nix.sh
d=$(nix build --no-link --print-out-paths "path:$W/lab#dinit" 2>/dev/null | tail -1)
printf '#!/bin/sh\nwhile :; do echo "$$ $(date +%%s)" >>%s/hb-$1; sleep 2; done\n' "$W" >"$W/hb.sh"; chmod +x "$W/hb.sh"
printf 'type = process\ncommand = %s/hb.sh dinit\nrestart = yes\n' "$W" >"$W/dinit.d/boot"
setsid nohup "$W/hb.sh" bare </dev/null >/dev/null 2>&1 &
setsid nohup "$P" -b "$R:/nix" "$d/bin/dinit" -u -q -d "$W/dinit.d" -p "$W/dinit.sock" </dev/null >/dev/null 2>&1 &
sleep 6
echo "G1 before logout, kumar's sessions: $(loginctl list-sessions --no-legend | awk -v u="$USER" '$3==u {print $1}' | tr '\n' ' ')(this one: $XDG_SESSION_ID)"
echo "G1 user manager active since: $(systemctl show "user@$(id -u).service" -p ActiveEnterTimestamp --value)"
date +%s >"$W/t-logout"
EOF

sleep "$WAIT"
s "$A" bash -s <<'EOF' 2>&1 | f
W=/ssd/kumar/sup-exp3
t0=$(cat "$W/t-logout"); t1=$(date +%s)
echo "G2 back after $((t1 - t0)) s, this session: $XDG_SESSION_ID"
loginctl list-sessions --no-legend | awk -v u="$USER" '$3==u {print $1}' | while read -r id; do
  [ "$id" = "$XDG_SESSION_ID" ] && continue
  echo "G2   other session $id: $(loginctl show-session "$id" -p State 2>/dev/null)"
done
ts=$(systemctl show "user@$(id -u).service" -p ActiveEnterTimestamp --value)
echo "G2 user manager active since: $ts ($([ "$(date -d "$ts" +%s)" -gt "$t0" ] && echo restarted after the logout || echo "not restarted: it ran through the window"))"
for t in bare dinit; do
  g=$(awk -v t0="$t0" '$2>=t0-5 { if (p) { d=$2-p; if (d>m) m=d }; p=$2 } END { print m+0 }' "$W/hb-$t")
  echo "G2 hb-$t biggest gap ${g}s over the window, last beat $(( t1 - $(tail -1 "$W/hb-$t" | cut -d' ' -f2) ))s ago"
done
ps -u "$USER" -o pid=,args= | grep -F "$W" | grep -v grep | awk '{print $1}' | xargs -r kill 2>/dev/null
sleep 1; rm -rf "$W"; echo "G2 cleaned"
EOF
