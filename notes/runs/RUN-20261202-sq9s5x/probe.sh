#!/usr/bin/env bash
# Runs ON a lab host (EXP-20261202-sq8s2g): probe.sh <iperf3> <server|-> <ceph:0|1>
# Prints tab-separated lines: host, step, value. Addresses are never printed.
set -uo pipefail
I=$1 S=$2 CE=$3
h=$(hostname -s)
r() { printf '%s\t%s\t%s\n' "$h" "$1" "$2"; }
for i in $(ls /sys/class/net); do
  case $i in lo|docker*|virbr*|veth*|br-*) continue;; esac
  [ "$(cat /sys/class/net/$i/operstate 2>/dev/null)" = up ] || continue
  r "link $i" "$(cat /sys/class/net/$i/speed 2>/dev/null) Mb/s"
done
if [ "$S" != - ]; then
  for dir in fwd rev; do
    f=; [ $dir = rev ] && f=-R
    o=$("$I" -c "$S" -p 5201 -P 4 -t 10 -f g $f 2>&1)
    sum=$(grep -E 'SUM.*receiver' <<<"$o" | grep -oE '[0-9.]+ Gbits/sec' | tail -1)
    [ -z "$sum" ] && sum=$(grep -E 'receiver' <<<"$o" | grep -oE '[0-9.]+ Gbits/sec' | tail -1)
    r "iperf3 $dir (to $S: $([ $dir = fwd ] && echo "this host sends" || echo "this host receives"))" "${sum:-FAILED: $(tail -1 <<<"$o" | sed -E 's/[0-9]{1,3}(\.[0-9]{1,3}){3}/<addr>/g' | cut -c1-80)}"
  done
fi
dl() { o=$(curl -s -o /dev/null -m 60 -w '%{size_download} %{time_total} %{speed_download}' "$2")
  read -r b t sp <<<"$o"; r "download $1" "$(awk -v b="$b" -v t="$t" -v s="$sp" 'BEGIN{printf "%.0f MB in %.1f s = %.1f MB/s", b/1e6, t, s/1e6}')"; }
dl cache.nixos.org https://cache.nixos.org/nar/0kb7hn8bmhzkz24gwfa5xrlz8cnzl3rz8z35kqa9624mlr2giqfq.nar.zst
dl cache.nixos-cuda.org 'https://cache.nixos-cuda.org/nar/0lri23yy8jl1r0l2zk66wr49f5xdzimkpspfj6d5fnk9al92wbjw.nar?hash=ffymvvplsvz5lpbfp31kbmjrm35pyzr5'
if [ "$CE" = 1 ]; then
  d=/cephfs2/$USER/nettest; mkdir -p "$d"; f=$d/$h-${SLURM_JOB_ID:-x}.bin
  # 1 GiB, at most 120 s each (attempt 1: 4 GiB at 10 MB/s took minutes per host)
  w=$(timeout 120 dd if=/dev/zero of="$f" bs=4M count=256 oflag=direct conv=fsync 2>&1 | tail -1)
  rd=$(timeout 120 dd if="$f" of=/dev/null bs=4M iflag=direct 2>&1 | tail -1)
  r "cephfs2 write 1 GiB direct" "$(grep -oE '[0-9.]+ [GkM]B/s' <<<"$w" || echo "timed out")"
  r "cephfs2 read 1 GiB direct" "$(grep -oE '[0-9.]+ [GkM]B/s' <<<"$rd" || echo "timed out")"
  rm -f "$f"; rmdir "$d" 2>/dev/null
fi
if [ -z "${SLURM_JOB_ID:-}" ]; then
  r linger "$(loginctl show-user "$USER" -p Linger 2>&1 | tr '\n' ' ')"
  c=$(crontab -l 2>&1); r "crontab -l" "exit $? $(head -1 <<<"$c" | cut -c1-60)"
fi
