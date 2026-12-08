#!/usr/bin/env bash
# RUN-20261207-mpmvrz (EXP-20261207-mpedww): do writes on ghost001's /srv slow synced 4 KiB
# writes there, and does the same load on the root disk leave /srv alone?
# Run from the neusis root on a machine with ssh to ghost001 (as ank, no root needed):
#   notes/runs/RUN-20261207-mpmvrz/run.sh
# Cases, one after another, 45 s apart: A probe alone; B probe + a build writing in
# /srv/nix-build; C probe + the same dd as ank into ~ on the root disk. Raw outputs go to
# out/, the summary to summary.txt and a ===RESULT=== line.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
host=${HOST:-ghost001}
out=$here/out
mkdir -p "$out"
rdir=exp-mpedww
r() { ssh -o BatchMode=yes "$host" "$@"; }

r "mkdir -p ~/$rdir"
scp -q -o BatchMode=yes "$here/load.nix" "$host:$rdir/load.nix"

# build a job on the host and print its output
job() {
  r "nix build --impure --no-link --print-out-paths --file ~/$rdir/load.nix \
       --argstr kind $1 --argstr seconds $2 --argstr nonce $1-\$(date +%s%N) 2>/dev/null | xargs cat"
}
disks() { r "awk '\$3==\"sda\"||\$3==\"sdc\"{print \$3, \$8, \$10, \$11, \$14}' /proc/diskstats"; }

run_case() {
  local name=$1 load=$2
  echo "== case $name ($load)" >&2
  disks >"$out/$name.disks-before"
  local t0
  t0=$(r date +%s)
  job probe 100 >"$out/$name.probe" &
  local probe=$!
  sleep 15
  case $load in
    none) ;;
    srv) job write 60 >"$out/$name.write" ;;
    root)
      r "s=\$(date +%s%N); timeout 60 dd if=/dev/zero of=\$HOME/$rdir/big bs=1M count=4096 status=none || true;
         sync \$HOME/$rdir/big; e=\$(date +%s%N);
         echo \"# \$(df -P ~ | tail -1)\"; echo \"\$(( s / 1000000 )) \$(( e / 1000000 )) \$(stat -c %s \$HOME/$rdir/big)\";
         rm -f \$HOME/$rdir/big" >"$out/$name.write"
      ;;
  esac
  wait "$probe"
  disks >"$out/$name.disks-after"
  r "journalctl -u saarthi-hub --since @$t0 --no-pager | grep -c 'slow statement' || true" >"$out/$name.slow"
  sleep 45
}

run_case A none
run_case B srv
run_case C root
r "rm -rf ~/$rdir"

python3 -I - "$out" >"$here/summary.txt" <<'PY'
import json, os, sys
out = sys.argv[1]
res = {}
for name in "ABC":
    lines = open(os.path.join(out, name + ".probe")).read().split("\n")
    fs = lines[0]
    samples = [tuple(map(int, l.split())) for l in lines[1:] if l.strip()]
    win = None
    wpath = os.path.join(out, name + ".write")
    mbps = None
    if os.path.exists(wpath):
        w = [l for l in open(wpath).read().split("\n") if l.strip() and not l.startswith("#")]
        s, e, b = map(int, w[-1].split())
        win = (s, e)
        mbps = round(b / 1e6 / ((e - s) / 1000), 1)
    sel = [lat for t, lat in samples if win is None or win[0] <= t <= win[1]]
    sel.sort()
    q = lambda p: round(sel[min(len(sel) - 1, int(p * len(sel)))] / 1000, 1)
    before = {l.split()[0]: list(map(int, l.split()[1:])) for l in open(os.path.join(out, name + ".disks-before")) if l.strip()}
    after = {l.split()[0]: list(map(int, l.split()[1:])) for l in open(os.path.join(out, name + ".disks-after")) if l.strip()}
    d = {}
    for dev in ("sda", "sdc"):
        dw, dsec, dms, dq = (a - b for a, b in zip(after[dev], before[dev]))
        d[dev] = {"writes": dw, "write_MB": round(dsec / 2048), "ms_per_write": round(dms / dw, 1) if dw else 0}
    res[name] = {
        "probe_fs": fs, "samples": len(sel), "p50_ms": q(0.5), "p95_ms": q(0.95), "p99_ms": q(0.99),
        "max_ms": round(sel[-1] / 1000, 1), "over_100ms": sum(x > 100_000 for x in sel),
        "over_1s": sum(x > 1_000_000 for x in sel), "load_MBps": mbps,
        "hub_slow_statements": int(open(os.path.join(out, name + ".slow")).read().strip() or 0),
        "disks": d,
    }
for k, v in res.items():
    print(k, json.dumps(v))
print("===RESULT===", json.dumps({k: {m: v[m] for m in ("p50_ms", "p99_ms", "max_ms", "over_1s", "load_MBps")} for k, v in res.items()}))
PY
cat "$here/summary.txt"
