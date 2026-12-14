#!/usr/bin/env bash
# Re-creates RUN-20261214-edhar1 for EXP-20261214-ed8n6r. Run from rogue (any machine with
# `ssh lgspark4` as kumar); everything runs on the sparks, unprivileged, with the perftest and
# rdma tools of their own OS (/usr/bin). Output: output.txt beside this script, with addresses
# and MACs redacted.
set -euo pipefail
out="${YAJNA_RUN_DIR:-$(dirname "$0")}"
mkdir -p "$out"

ssh -o BatchMode=yes lgspark4 'NEUSIS_ENV=off bash -s' <<'EOF' 2>&1 | sed -u -E 's/fe80:[0-9a-f:]+/<link-local>/g; s/([0-9a-f]{2}:){5}[0-9a-f]{2}/<mac>/g; s/([0-9]{1,3}\.){3}[0-9]{1,3}/<ip>/g' | tee "$out/output.txt"
set -u
# GID index 0 is RoCE v1: the destination MAC comes from the link-local GID itself. Index 1
# (RoCE v2) needs a neighbour lookup over an IP address, which these ports lack, and fails
# with "Failed to modify QP to RTR" (output-1-rocev2.txt, the first attempt).
G=${GID_INDEX:-0}
DEVS="rocep1s0f0 roceP2p1s0f0 rocep1s0f1 roceP2p1s0f1"
r3() { ssh -n -o BatchMode=yes lgspark3 "$@"; }
info() {
  for d in /sys/class/infiniband/*; do
    n=${d##*/}; p=$d/ports/1
    printf '  %-13s %-14s %s %-8s %-18s gid1 %s\n' "$n" "$(ls $d/device/net)" \
      "$(cat $d/device/net/*/address)" "$(cut -d' ' -f2 $p/state)" "$(cat $p/rate)" "$(cat $p/gids/1)"
  done
}
echo "== 1. devices"; echo "lgspark4:"; info; echo "lgspark3:"; r3 "$(declare -f info); info"
perftest_v() { ib_write_bw --version 2>&1 | head -1; }
echo "perftest: $(perftest_v)"

# one RDMA write test: server on lgspark3 dev $2, client on lgspark4 dev $1; prints the
# BW line or the error
pair() { # client-dev server-dev port duration extra...
  local c=$1 s=$2 port=$3 dur=$4; shift 4
  r3 "timeout $((dur+15)) ib_write_bw -d $s -x $G -p $port -D $dur -F --report_gbits $* >/dev/null 2>&1" &
  local sp=$!; sleep 2
  local o; o=$(timeout $((dur+12)) ib_write_bw -d "$c" -x $G -p "$port" -D "$dur" -F --report_gbits "$@" lgspark3 2>&1)
  wait $sp 2>/dev/null
  local bw; bw=$(awk '/^ *[0-9]+ +[0-9]+/{print $4" Gb/s (avg)"}' <<<"$o" | tail -1)
  # a pair with no cable between them still "connects" (RoCE v1 needs no route) and reports 0
  if [ -n "$bw" ] && [ "${bw%% *}" != 0.000000 ]; then echo "OK $bw"; else echo "FAIL $(grep -m1 -iE 'error|fail|unable|timeout|exceed|couldn' <<<"$o" || echo "${o##*$'\n'}")"; fi
}

echo "== 2. map lgspark4 -> lgspark3 (2 s writes, 64 KiB)"
ok=()
for c in $DEVS; do for s in $DEVS; do
  res=$(pair "$c" "$s" 18515 2)
  printf '  %-13s -> %-13s %s\n' "$c" "$s" "$res"
  [[ $res == OK* ]] && ok+=("$c:$s")
done; done
echo "connected pairs: ${ok[*]:-none}"

echo "== 3. bandwidth and latency on the connected pairs"
for cs in "${ok[@]}"; do
  c=${cs%%:*}; s=${cs##*:}
  echo "-- $c -> $s, one function, 1 QP, 5 s: $(pair "$c" "$s" 18516 5)"
  echo "-- $c -> $s, one function, 4 QPs, 5 s: $(pair "$c" "$s" 18517 5 -q 4)"
  echo "-- $c -> $s, one function, 8 QPs, 1 MiB, 5 s: $(pair "$c" "$s" 18519 5 -q 8 -s 1048576)"
  r3 "timeout 30 ib_write_lat -d $s -x $G -p 18518 -F >/dev/null 2>&1" & sp=$!; sleep 2
  lat=$(timeout 25 ib_write_lat -d "$c" -x $G -p 18518 -F lgspark3 2>&1 | awk '/^ *2 +[0-9]+/{print "t_typical " $5 " us, t_avg " $6 " us"}')
  wait $sp 2>/dev/null; echo "-- $c -> $s, latency (2 B writes): ${lat:-FAIL}"
done
# both functions of the same physical port at once (rocep1s0fN with roceP2p1s0fN)
for n in 0 1; do
  a=""; b=""
  for cs in "${ok[@]}"; do
    [[ $cs == rocep1s0f$n:* ]] && a=$cs; [[ $cs == roceP2p1s0f$n:* ]] && b=$cs
  done
  [ -n "$a" ] && [ -n "$b" ] || continue
  echo "-- both functions of lgspark4 port $n at once, 4 QPs each, 5 s:"
  pair "${a%%:*}" "${a##*:}" 18520 5 -q 4 | sed 's/^/   '"$a"' /' &
  pair "${b%%:*}" "${b##*:}" 18521 5 -q 4 | sed 's/^/   '"$b"' /'
  wait
done

echo "== 4. lgspark2 over lgspark4's port 1"
for i in enp1s0f1np1 enP2p1s0f1np1; do
  echo "  $i: $(ping -6 -c2 -W2 ff02::1%$i 2>/dev/null | awk '/bytes from/{print $4}' | sort -u | tr '\n' ' ')"
done
own=$(awk '{print $2}' /etc/ssh/ssh_host_ed25519_key.pub)
for a in $(ping -6 -c2 -W2 ff02::1%enp1s0f1np1 2>/dev/null | awk '/bytes from/{sub(/%.*/,"",$4); print $4}' | sort -u); do
  k=$(ssh-keyscan -t ed25519 "$a%enp1s0f1np1" 2>/dev/null | awk '{print $3}')
  [ -z "$k" ] || [ "$k" = "$own" ] && continue
  echo "  peer host key: ${k: -16} (lgspark2's recorded key ends ...$(echo AAAAC3NzaC1lZDI1NTE5AAAAIJR29nD5ZehkmINM1ymBYPC6MD4wG4gyW1nyC7KtKLaF | tail -c 17))"
  echo "  ssh as kumar: $(timeout 15 ssh -n -o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR "kumar@$a%enp1s0f1np1" hostname 2>&1 | tail -1)"
  break
done
echo "  management address: $(timeout 8 bash -c 'echo > /dev/tcp/lgspark2/22' 2>&1 | tail -1 || true)"
EOF
