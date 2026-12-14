#!/usr/bin/env bash
# RUN-20261214-edhar1, follow-up: run.sh found lgspark4's port 0 (rocep1s0f0, roceP2p1s0f0)
# cabled to lgspark3's port 0 at ~13.5 Gb/s per function, whatever the QPs or message size
# (and counted 0 Gb/s as connected, so its two-function test used wrong pairs). Here, on the
# real pairs: RoCE error counters before and after, write/read/send bandwidth, both functions at
# once, both directions at once, and a message-size sweep. From rogue; output followup.txt.
set -euo pipefail
out="${YAJNA_RUN_DIR:-$(dirname "$0")}"
ssh -o BatchMode=yes lgspark4 'NEUSIS_ENV=off bash -s' <<'EOS' 2>&1 | sed -u -E 's/fe80:[0-9a-f:]+/<link-local>/g; s/([0-9a-f]{2}:){5}[0-9a-f]{2}/<mac>/g; s/([0-9]{1,3}\.){3}[0-9]{1,3}/<ip>/g' | tee "$out/followup.txt"
set -u
r3() { ssh -n -o BatchMode=yes lgspark3 "$@"; }
cnt() { # nonzero error/flow-control counters of a device
  for f in /sys/class/infiniband/$1/ports/1/hw_counters/* /sys/class/infiniband/$1/ports/1/counters/*; do
    v=$(cat $f 2>/dev/null) || continue; [ "$v" != 0 ] && printf '%s=%s ' "${f##*/}" "$v"
  done; echo
}
bw() { # tool client-dev server-dev port dur extra... → avg Gb/s or FAIL
  local t=$1 c=$2 s=$3 port=$4 dur=$5; shift 5
  r3 "timeout $((dur+15)) $t -d $s -x 0 -p $port -D $dur -F --report_gbits $* >/dev/null 2>&1" & local sp=$!
  sleep 2
  local o; o=$(timeout $((dur+12)) $t -d "$c" -x 0 -p "$port" -D "$dur" -F --report_gbits "$@" lgspark3 2>&1)
  wait $sp 2>/dev/null
  awk '/^ *[0-9]+ +[0-9]+/{v=$4} END{ if (v+0 > 0) print v " Gb/s"; else print "FAIL" }' <<<"$o"
}
echo "== counters before"; for d in rocep1s0f0 roceP2p1s0f0; do echo "lgspark4 $d: $(cnt $d)"; echo "lgspark3 $d: $(r3 "$(declare -f cnt); cnt $d")"; done
echo "== netdev mtu / pause"; for i in enp1s0f0np0 enP2p1s0f0np0; do echo "lgspark4 $i mtu $(cat /sys/class/net/$i/mtu); active_mtu $(ibv_devinfo -d ${i/enp1s0f0np0/rocep1s0f0} 2>/dev/null | awk '/active_mtu/{print $2}')"; done
ibv_devinfo -d rocep1s0f0 | grep -E 'active_mtu|active_speed|active_width|link_layer' | sed 's/^/  /'
echo "== one function, rocep1s0f0 -> rocep1s0f0, 5 s"
echo "write: $(bw ib_write_bw rocep1s0f0 rocep1s0f0 18601 5)"
echo "read:  $(bw ib_read_bw rocep1s0f0 rocep1s0f0 18602 5)"
echo "send:  $(bw ib_send_bw rocep1s0f0 rocep1s0f0 18603 5)"
echo "write, 4 KiB messages: $(bw ib_write_bw rocep1s0f0 rocep1s0f0 18604 5 -s 4096)"
echo "write, 8 MiB messages: $(bw ib_write_bw rocep1s0f0 rocep1s0f0 18605 5 -s 8388608)"
echo "write, bidirectional: $(bw ib_write_bw rocep1s0f0 rocep1s0f0 18606 5 -b)"
echo "== both functions of port 0 at once (rocep1s0f0->rocep1s0f0, roceP2p1s0f0->roceP2p1s0f0), 4 QPs, 5 s"
a=$(mktemp); bw ib_write_bw rocep1s0f0 rocep1s0f0 18610 5 -q 4 >"$a" &
b=$(bw ib_write_bw roceP2p1s0f0 roceP2p1s0f0 18611 5 -q 4); wait
echo "rocep1s0f0: $(cat $a); roceP2p1s0f0: $b"; rm -f "$a"
echo "== counters after"; for d in rocep1s0f0 roceP2p1s0f0; do echo "lgspark4 $d: $(cnt $d)"; echo "lgspark3 $d: $(r3 "$(declare -f cnt); cnt $d")"; done
echo "== CPU/NUMA: which CPUs perftest ran on is not pinned; lscpu summary"
lscpu | grep -E 'Model name|^CPU\(s\)|NUMA node\(s\)' | sed 's/^/  /'
EOS
