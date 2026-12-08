#!/usr/bin/env bash
# EXP-20261207-k9yf4e follow-up: run.sh's systemd probe exited 1 with an empty log, its
# process-compose status line showed only a debug message, and the real user manager did not
# restart over the no-session window. This reruns the probe with debug logging, shows
# process-compose's status output whole, and looks at logind while a detached process outlives
# its session. Writes followup.txt here (or $YAJNA_RUN_DIR); removes /ssd/kumar/sup-exp2.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}
A=lgspark4 W=/ssd/kumar/sup-exp2
s() { ssh -o BatchMode=yes -o ConnectTimeout=10 -o ControlMaster=no -o ControlPath=none "$@"; }
f() { tr -d '\r' | sed 's/\.lmb\.internal//g' | tee -a "$out/followup.txt"; }
: >"$out/followup.txt"
s "$A" "rm -rf $W; mkdir -p $W/lab"
rsync -q --chmod=u+w "$here/lab/flake.nix" "$here/lab/flake.lock" "$A:$W/lab/"

s "$A" bash -s <<'EOF' 2>&1 | f
W=/ssd/kumar/sup-exp2 E=/ssd/kumar/proot-exp; R=$E/store-termux P=$E/bin/termux/bin/proot
export PROOT_TMP_DIR=$R
mkdir -p "$W/units" "$W/rt"; chmod 700 "$W/rt"
printf '[Unit]\nDescription=empty\n' >"$W/units/default.target"
echo "F1 systemd --user in proot, debug log:"
env -u DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR="$W/rt" SYSTEMD_UNIT_PATH="$W/units" \
  SYSTEMD_LOG_LEVEL=debug SYSTEMD_LOG_TARGET=console \
  timeout 20 "$P" -b "$R:/nix" /usr/lib/systemd/systemd --user 2>&1 | grep -viE '^\s*$' | tail -12 | sed 's/^/F1   /' | cut -c1-220
echo "F1 exit ${PIPESTATUS[0]}"
echo "F1 the same outside proot, for comparison:"
env -u DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR="$W/rt" SYSTEMD_UNIT_PATH="$W/units" \
  SYSTEMD_LOG_LEVEL=debug SYSTEMD_LOG_TARGET=console \
  timeout 20 /usr/lib/systemd/systemd --user 2>&1 | grep -viE '^\s*$' | tail -6 | sed 's/^/F1   /' | cut -c1-220
echo "F1 exit ${PIPESTATUS[0]}; leftovers: $(ps -u "$USER" -o args= | grep -F "$W/rt" | grep -vc grep)"

. /cephfs/kumar/nix-tools/templates/spark-nix.sh
c=$(nix build --no-link --print-out-paths "path:$W/lab#process-compose" 2>/dev/null | tail -1)
printf 'version: "0.5"\nprocesses:\n  daemon:\n    command: sleep 300\n' >"$W/pc.yaml"
setsid nohup "$P" -b "$R:/nix" "$c/bin/process-compose" -f "$W/pc.yaml" -L "$W/pc.log" -U -u "$W/pc.sock" up -t=false </dev/null >/dev/null 2>&1 &
sleep 6
echo "F2 process-compose process list:"
"$P" -b "$R:/nix" "$c/bin/process-compose" -L "$W/pc-client.log" -U -u "$W/pc.sock" process list 2>&1 | grep -v '"level":"debug"' | sed 's/^/F2   /' | cut -c1-160
"$P" -b "$R:/nix" "$c/bin/process-compose" -L "$W/pc-client.log" -U -u "$W/pc.sock" down >/dev/null 2>&1

setsid nohup sleep 900 </dev/null >/dev/null 2>&1 &
echo $! >"$W/sleep.pid"
echo "F3 session of the detached sleep: $(cat /proc/$!/cgroup)"
EOF

sleep 20
s "$A" bash -s <<'EOF' 2>&1 | f
W=/ssd/kumar/sup-exp2
pid=$(cat "$W/sleep.pid")
echo "F3 from a new session, 20 s after the first logged out:"
loginctl list-sessions --no-legend 2>/dev/null | awk -v u="$USER" '$3==u' | while read -r id rest; do
  echo "F3   session $id: $(loginctl show-session "$id" -p State -p Remote -p Leader 2>/dev/null | tr '\n' ' ')"
done
echo "F3   user: $(loginctl show-user "$USER" -p State -p Sessions 2>/dev/null | tr '\n' ' ')"
echo "F3   detached sleep alive: $(kill -0 "$pid" 2>/dev/null && echo yes || echo no), in $(cat /proc/"$pid"/cgroup 2>/dev/null)"
kill "$pid" 2>/dev/null
ps -u "$USER" -o pid=,args= | grep -F "$W" | grep -v grep | awk '{print $1}' | xargs -r kill 2>/dev/null
rm -rf "$W"
echo "F3 cleaned"
EOF
