#!/bin/bash
# EXP-20261207-k9yf4e, the part that runs ON lgspark4 (run.sh copies it to $W). One mode per
# step; prints "R <tag> ..." lines. Everything lives in $W; nothing touches the home.
#   setup      build dinit and process-compose, write their configs and the test scripts
#   start      start, detached with setsid: a bare heartbeat (hbA), dinit, process-compose
#   startB     start a second bare heartbeat (hbB), from the session run.sh then kills
#   sessions   kumar's logind sessions and user state
#   usermgr    did the real user manager stop during the window (no session left)?
#   check      did every heartbeat keep beating through the window with no session?
#   order      did each supervisor's oneshot finish before its daemon started?
#   restart    kill each supervised daemon, see whether it comes back
#   status     each supervisor's own view, from a new proot
#   cost       memory and CPU of what is running
#   systemd    does `systemd --user` start inside proot (its own unit path and runtime dir)?
#   cleanup    stop everything and remove $W
set -u
W=/ssd/kumar/sup-exp E=/ssd/kumar/proot-exp R=$E/store-termux P=$E/bin/termux/bin/proot
export PROOT_TMP_DIR=$R
p() { "$P" -b "$R:/nix" "$@"; }
r() { echo "R $*"; }
now() { date +%s; }
mode=${1:?mode}

case $mode in
setup)
  mkdir -p "$W/dinit.d" "$W/units" "$W/rt"
  . /cephfs/kumar/nix-tools/templates/spark-nix.sh
  d=$(nix build --no-link --print-out-paths "path:$W/lab#dinit" 2>"$W/build.log" | tail -1)
  c=$(nix build --no-link --print-out-paths "path:$W/lab#process-compose" 2>>"$W/build.log" | tail -1)
  echo "$d" >"$W/dinit.path"; echo "$c" >"$W/pc.path"
  r setup dinit "${d##*/}" process-compose "${c##*/}"
  # a daemon that beats every 2 s with its pid; a oneshot that records when it ran
  printf '#!/bin/sh\nwhile :; do echo "$$ $(date +%%s)" >>%s/hb-$1; sleep 2; done\n' "$W" >"$W/hb.sh"
  printf '#!/bin/sh\nsleep 2; date +%%s.%%N >%s/prep-$1\n' "$W" >"$W/prep.sh"
  chmod +x "$W/hb.sh" "$W/prep.sh"
  cat >"$W/dinit.d/boot" <<EOF
type = internal
depends-on = daemon
EOF
  cat >"$W/dinit.d/prep" <<EOF
type = scripted
command = $W/prep.sh dinit
EOF
  cat >"$W/dinit.d/daemon" <<EOF
type = process
command = $W/hb.sh dinit
depends-on = prep
restart = yes
logfile = $W/daemon-dinit.log
EOF
  cat >"$W/pc.yaml" <<EOF
version: "0.5"
processes:
  prep:
    command: $W/prep.sh pc
    availability:
      restart: "no"
  daemon:
    command: $W/hb.sh pc
    depends_on:
      prep:
        condition: process_completed_successfully
    availability:
      restart: always
      backoff_seconds: 2
EOF
  printf '[Unit]\nDescription=empty default target for the probe\n' >"$W/units/default.target"
  ;;
start)
  setsid nohup "$W/hb.sh" A </dev/null >/dev/null 2>&1 &
  setsid nohup "$P" -b "$R:/nix" "$(cat "$W/dinit.path")/bin/dinit" -u -q -d "$W/dinit.d" \
    -p "$W/dinit.sock" -l "$W/dinit.log" </dev/null >/dev/null 2>&1 &
  setsid nohup "$P" -b "$R:/nix" "$(cat "$W/pc.path")/bin/process-compose" -f "$W/pc.yaml" \
    -L "$W/pc.log" -U -u "$W/pc.sock" up -t=false --keep-project </dev/null >/dev/null 2>&1 &
  sleep 12
  for t in A dinit pc; do r start "hb-$t lines=$(wc -l <"$W/hb-$t" 2>/dev/null || echo 0)"; done
  r start "cgroup of hb-A: $(cat /proc/"$(tail -1 "$W/hb-A" | cut -d' ' -f1)"/cgroup 2>/dev/null | tr '\n' ' ')"
  date +%s >"$W/t-logout"
  ;;
startB)
  setsid nohup "$W/hb.sh" B </dev/null >/dev/null 2>&1 &
  sleep 5; r startB "hb-B lines=$(wc -l <"$W/hb-B")"
  ;;
sessions)
  r sessions "$(loginctl show-user "$USER" -p State -p Sessions 2>&1 | tr '\n' ' ')"
  ;;
usermgr)
  # the real user manager stops when kumar's last session ends (Linger=no); if it started again
  # after the logout, the window really had no session
  ts=$(systemctl show "user@$(id -u).service" -p ActiveEnterTimestamp --value)
  e=$(date -d "$ts" +%s 2>/dev/null || echo 0)
  r usermgr "user@$(id -u) active since $ts ($([ "$e" -gt "$(cat "$W/t-logout")" ] && echo "restarted after the logout: no session in between" || echo "NOT restarted: a session may have stayed"))"
  ;;
check)
  t0=$(cat "$W/t-logout"); t1=$(now)
  for t in A B dinit pc; do
    f=$W/hb-$t
    [ -s "$f" ] || { r check "hb-$t no file"; continue; }
    # biggest gap between beats from logout until now, and the age of the last beat
    g=$(awk -v t0="$t0" '$2>=t0-5 { if (p) { d=$2-p; if (d>m) m=d }; p=$2 } END { print m+0 }' "$f")
    a=$(( t1 - $(tail -1 "$f" | cut -d' ' -f2) ))
    r check "hb-$t window $((t1 - t0))s, biggest gap ${g}s, last beat ${a}s ago, pids $(cut -d' ' -f1 "$f" | sort -u | wc -l)"
  done
  ;;
order)
  for t in dinit pc; do
    pr=$(cut -d. -f1 "$W/prep-$t" 2>/dev/null) first=$(head -1 "$W/hb-$t" 2>/dev/null | cut -d' ' -f2)
    r order "$t prep ${pr:-missing} first-beat ${first:-missing} ($([ -n "$pr" ] && [ -n "$first" ] && [ "$first" -ge "$pr" ] && echo after || echo NOT-after))"
  done
  ;;
restart)
  for t in dinit pc; do
    old=$(tail -1 "$W/hb-$t" | cut -d' ' -f1)
    kill -9 "$old" 2>/dev/null; k=$(now)
    n=
    for i in $(seq 1 20); do
      sleep 1
      n=$(tail -1 "$W/hb-$t" | cut -d' ' -f1)
      [ "$n" != "$old" ] && break
    done
    r restart "$t killed $old, now $n ($([ "$n" != "$old" ] && echo "restarted in $(( $(now) - k ))s" || echo "NOT restarted in 20s"))"
  done
  ;;
status)
  r status "dinit: $(p "$(cat "$W/dinit.path")/bin/dinitctl" -u -p "$W/dinit.sock" list 2>&1 | tr -s ' ' | tr '\n' ';')"
  r status "pc: $(p "$(cat "$W/pc.path")/bin/process-compose" -U -u "$W/pc.sock" process list 2>&1 | tr -s ' ' | tr '\n' ';' | cut -c1-200)"
  ;;
cost)
  sleep 30
  ps -u "$USER" -o pid=,rss=,time=,etimes=,args= | grep -F "$W" | grep -v -e grep -e 'remote.sh' |
    awk '{ a=""; for (i=5;i<=NF;i++) a=a" "$i; printf "R cost rss=%dMB cpu=%s up=%ss%s\n", $2/1024, $3, $4, substr(a,1,110) }'
  ;;
systemd)
  rm -rf "$W/rt"; mkdir -p -m 700 "$W/rt"
  ( env -u DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR="$W/rt" SYSTEMD_UNIT_PATH="$W/units" \
      timeout 20 "$P" -b "$R:/nix" /usr/lib/systemd/systemd --user >"$W/systemd.log" 2>&1
    echo $? >"$W/systemd.rc" ) &
  sleep 8
  st=$(env -u DBUS_SESSION_BUS_ADDRESS XDG_RUNTIME_DIR="$W/rt" timeout 8 "$P" -b "$R:/nix" systemctl --user is-system-running 2>&1 | tr '\n' ' ')
  wait
  r systemd "exit $(cat "$W/systemd.rc") (124 = still running when timeout stopped it); is-system-running: ${st:-nothing}"
  grep -iE 'fail|error|cgroup|denied|refus|not supported|started|startup' "$W/systemd.log" | head -6 | sed 's/^/R systemd log: /' | cut -c1-200
  r systemd "leftover processes: $(ps -u "$USER" -o args= | grep -F "$W/rt" | grep -vc grep)"
  ;;
cleanup)
  p "$(cat "$W/dinit.path")/bin/dinitctl" -u -p "$W/dinit.sock" shutdown >/dev/null 2>&1
  p "$(cat "$W/pc.path")/bin/process-compose" -U -u "$W/pc.sock" down >/dev/null 2>&1
  sleep 3
  ps -u "$USER" -o pid=,args= | grep -F "$W" | grep -v -e grep -e remote.sh | awk '{print $1}' | xargs -r kill 2>/dev/null
  sleep 1
  r cleanup "left: $(ps -u "$USER" -o args= | grep -F "$W" | grep -v -e grep -e remote.sh | wc -l)"
  rm -rf "$W"
  ;;
esac
