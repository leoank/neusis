#!/usr/bin/env bash
# RUN-20261214-edhar1, follow-up 3: data lgspark4 -> lgspark3 runs at 13.5 Gb/s, lgspark3 ->
# lgspark4 at 109, with no RoCE error counter moving. Ethernet pause, discard and drop counters
# (ethtool -S, deltas) on both ends of port 0 during a 5 s write lgspark4 -> lgspark3, and any tx
# rate limit or qdisc on the netdevs. From rogue; output followup3.txt.
set -euo pipefail
out="${YAJNA_RUN_DIR:-$(dirname "$0")}"
ssh -o BatchMode=yes lgspark4 'NEUSIS_ENV=off bash -s' <<'EOS' 2>&1 | sed -u -E 's/fe80:[0-9a-f:]+/<link-local>/g; s/([0-9a-f]{2}:){5}[0-9a-f]{2}/<mac>/g; s/([0-9]{1,3}\.){3}[0-9]{1,3}/<ip>/g' | tee "$out/followup3.txt"
set -u
snap='ethtool -S enp1s0f0np0 2>&1 | grep -E "pause|discard|drop|out_of_buffer|buffer|ecn|cnp|_err" | grep -vE ": 0$" | sort'
lim='for q in /sys/class/net/enp1s0f0np0/queues/tx-*/tx_maxrate; do v=$(cat $q); [ "$v" != 0 ] && echo "  $q=$v"; done; tc qdisc show dev enp1s0f0np0 | head -3 | sed "s/^/  /"; ethtool -a enp1s0f0np0 2>&1 | sed "s/^/  /"'
echo "== tx limits, lgspark4"; bash -c "$lim"; echo "== tx limits, lgspark3"; ssh -n lgspark3 "$lim"
bash -c "$snap" > /tmp/edhar1-a4; ssh -n lgspark3 "$snap" > /tmp/edhar1-a3
ssh -n lgspark3 'timeout 22 ib_write_bw -d rocep1s0f0 -x 0 -p 18801 -D 5 -F --report_gbits >/dev/null 2>&1' & s=$!; sleep 2
echo "write lgspark4 -> lgspark3: $(timeout 18 ib_write_bw -d rocep1s0f0 -x 0 -p 18801 -D 5 -F --report_gbits lgspark3 2>&1 | awk '/^ *[0-9]+ +[0-9]+/{print $4" Gb/s"}')"; wait $s
bash -c "$snap" > /tmp/edhar1-b4; ssh -n lgspark3 "$snap" > /tmp/edhar1-b3
d() { join -a2 -e0 -o 0,1.2,2.2 <(sed 's/: */ /' $1) <(sed 's/: */ /' $2) | awk '$3-$2 != 0 {printf "  %s +%d\n", $1, $3-$2}'; }
echo "== counter deltas, lgspark4 (sender)"; d /tmp/edhar1-a4 /tmp/edhar1-b4
echo "== counter deltas, lgspark3 (receiver)"; d /tmp/edhar1-a3 /tmp/edhar1-b3
rm -f /tmp/edhar1-[ab][34]
EOS
