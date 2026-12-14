#!/usr/bin/env bash
# RUN-20261214-edhar1, follow-up 2: followup.sh showed writes lgspark4 -> lgspark3 at 13.5 Gb/s
# but reads (data lgspark3 -> lgspark4) at 80 Gb/s, and no error counter moving. Is it the
# direction (into lgspark3) or the initiator? Writes with lgspark3 as client, and the PCIe
# link of each ConnectX-7 function on both sparks. From rogue; output followup2.txt.
set -euo pipefail
out="${YAJNA_RUN_DIR:-$(dirname "$0")}"
ssh -o BatchMode=yes lgspark4 'NEUSIS_ENV=off bash -s' <<'EOS' 2>&1 | sed -u -E 's/fe80:[0-9a-f:]+/<link-local>/g; s/([0-9a-f]{2}:){5}[0-9a-f]{2}/<mac>/g; s/([0-9]{1,3}\.){3}[0-9]{1,3}/<ip>/g' | tee "$out/followup2.txt"
set -u
pcie='for d in /sys/class/infiniband/*; do p=$(readlink -f $d/device); printf "  %-13s %s x%s (max %s x%s)\n" ${d##*/} "$(cat $p/current_link_speed)" "$(cat $p/current_link_width)" "$(cat $p/max_link_speed)" "$(cat $p/max_link_width)"; done'
echo "== PCIe lgspark4"; bash -c "$pcie"
echo "== PCIe lgspark3"; ssh -n -o BatchMode=yes lgspark3 "$pcie"
one() { # client-host tool dev port → Gb/s (server on the other spark)
  local ch=$1 t=$2 d=$3 port=$4 srv cli
  if [ "$ch" = lgspark3 ]; then
    timeout 22 $t -d $d -x 0 -p $port -D 5 -F --report_gbits >/dev/null 2>&1 & srv=$!; sleep 2
    cli=$(ssh -n -o BatchMode=yes lgspark3 "timeout 18 $t -d $d -x 0 -p $port -D 5 -F --report_gbits lgspark4 2>&1")
  else
    ssh -n -o BatchMode=yes lgspark3 "timeout 22 $t -d $d -x 0 -p $port -D 5 -F --report_gbits >/dev/null 2>&1" & srv=$!; sleep 2
    cli=$(timeout 18 $t -d $d -x 0 -p $port -D 5 -F --report_gbits lgspark3 2>&1)
  fi
  wait $srv 2>/dev/null
  awk '/^ *[0-9]+ +[0-9]+/{v=$4} END{ if (v+0 > 0) print v " Gb/s"; else print "FAIL" }' <<<"$cli"
}
echo "== rocep1s0f0, 5 s each"
echo "write lgspark3 -> lgspark4 (client lgspark3): $(one lgspark3 ib_write_bw rocep1s0f0 18701)"
echo "write lgspark4 -> lgspark3 (client lgspark4): $(one lgspark4 ib_write_bw rocep1s0f0 18702)"
echo "read by lgspark3 (data lgspark4 -> lgspark3): $(one lgspark3 ib_read_bw rocep1s0f0 18703)"
echo "read by lgspark4 (data lgspark3 -> lgspark4): $(one lgspark4 ib_read_bw rocep1s0f0 18704)"
echo "send lgspark3 -> lgspark4: $(one lgspark3 ib_send_bw rocep1s0f0 18705)"
echo "== roceP2p1s0f0, write lgspark3 -> lgspark4: $(one lgspark3 ib_write_bw roceP2p1s0f0 18706)"
EOS
