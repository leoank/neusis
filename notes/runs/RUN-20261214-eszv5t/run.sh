#!/usr/bin/env bash
# EXP-20261214-ed8pcx: RUN-20261211-rc86z7's measurement, oppy -> lgspark4, while leoank's policy (policy.sh on)
# homes every node on ghost001's derper. oppy has sandhi without a TUN, so flows go through `ssh -o ProxyCommand='sandhi connect %h %p'`, sandhi's
# userspace proxy, rather than rogue's TUN. From the repo root on rogue (it drives oppy over ssh):
#   notes/runs/RUN-20261214-eszv5t/run.sh
# 1 oppy's own link (Cloudflare) and sandhi's path to lgspark4 (`sandhi ping`, `sandhi peer`);
# 2 one 64 MB flow, twice; 3 four parallel 32 MB flows, twice; 4 CPU on oppy (sandhi, ssh) and
# on lgspark4 (sandhi, proot, sshd) during one 128 MB flow. Addresses are replaced by <addr>.
# Writes out.txt and results.txt here (or $YAJNA_RUN_DIR).
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd); out=${YAJNA_RUN_DIR:-$here}; mkdir -p "$out"
repo=$(cd "$here/../../.." && pwd)
log=$out/out.txt; : >"$log"
scrub() { sed -E -e 's/\.lmb\.internal//g' -e 's/\b([0-9]{1,3})\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\b/<addr>/g'; }
r() { echo "R $*" | scrub | tee -a "$log"; }
K=$(nix eval --raw "$repo#neusis.machines.lgspark4.hostPubkey")
o() { ssh -o BatchMode=yes oppy "$@" </dev/null; }
# the helper on oppy: flow <MB> prints MB/s of one ssh stream of zeros to lgspark4 through sandhi
o "cat > /tmp/eszv5t-flow <<'EOS'
#!/usr/bin/env bash
printf '%s %s\n' sandhi-lgspark4.leoank '$K' > /tmp/eszv5t-kh
t0=\$(date +%s.%N)
head -c \$((\$1 * 1048576)) /dev/zero | ssh -o BatchMode=yes -o StrictHostKeyChecking=yes -o UserKnownHostsFile=/tmp/eszv5t-kh -o ProxyCommand='sandhi connect %h %p' kumar@sandhi-lgspark4.leoank 'cat >/dev/null'
t1=\$(date +%s.%N)
echo \"\$1 \$t0 \$t1\" | awk '{ printf \"%.1f\n\", \$1 / (\$3 - \$2) }'
EOS
chmod +x /tmp/eszv5t-flow"
CF=https://speed.cloudflare.com B=67108864
r "1 oppy up $(o "head -c $B /dev/zero | curl -sS -o /dev/null -w '%{speed_upload}' --data-binary @- $CF/__up" | awk '{ printf "%.1f", $1 / 1e6 }') MB/s, down $(o "curl -sS -o /dev/null -w '%{speed_download}' '$CF/__down?bytes=$B'" | awk '{ printf "%.1f", $1 / 1e6 }') MB/s"
o /tmp/eszv5t-flow 8 >/dev/null   # settle the path
r "1 sandhi ping: $(o 'sandhi ping sandhi-lgspark4.leoank.internal 2>&1 | tail -3' | tr '\n' ' ')"
r "1 sandhi peer: $(o 'sandhi peer sandhi-lgspark4 2>&1 | grep -iE "path|relay|direct|derp|endpoint|latency" | head -5' | tr '\n' ' ')"
for i in 1 2; do r "2 one flow run $i: $(o /tmp/eszv5t-flow 64) MB/s"; done
for i in 1 2; do
  r "3 four flows run $i: $(o 's=$(date +%s.%N); for j in 1 2 3 4; do /tmp/eszv5t-flow 32 > /tmp/eszv5t-par.$j & done; wait; e=$(date +%s.%N); echo "each $(cat /tmp/eszv5t-par.* | tr "\n" " ")MB/s; aggregate $(echo "$s $e" | awk "{ printf \"%.1f\", 128 / (\$2 - \$1) }") MB/s"')"
done
# CPU on both ends during one 128 MB flow
o '/tmp/eszv5t-flow 128 > /tmp/eszv5t-one' &
sleep 3
oc=$(o 'top -b -n 2 -d 3 -u ank | awk "/^top -/ { n++ } n == 2 && \$1 ~ /^[0-9]+\$/ && \$9 + 0 > 3 { printf \"%s %s%%; \", \$12, \$9 }"')
sc=$(ssh -o BatchMode=yes lgspark4 'top -b -n 2 -d 3 -u kumar | awk "/^top -/ { n++ } n == 2 && \$1 ~ /^[0-9]+\$/ && \$9 + 0 > 3 { printf \"%s %s%%; \", \$12, \$9 }"' </dev/null)
wait
r "4 one flow 128 MB: $(o 'cat /tmp/eszv5t-one') MB/s; oppy: $oc; lgspark4: $sc"
r "4 sandhi peer after: $(o 'sandhi peer sandhi-lgspark4 2>&1 | grep -iE "path|relay|direct|derp|rx|tx" | head -5' | tr '\n' ' ')"
o 'rm -f /tmp/eszv5t-*'
grep -E '^R ' "$log" >"$out/results.txt"
