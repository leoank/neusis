#!/usr/bin/env bash
# EXP-20261202-mnrzmy: what /flash is on the sparks and the other scientific computing machines,
# and whether it can hold a Nix store, its SQLite database and caches.
# From the repo root on rogue (ssh to the hosts):
#   notes/runs/RUN-20261202-mns01z/run.sh [host...]   (default: lgspark1 lgspark4 lgspark5 hex hal)
# Writes probe-<host>.txt and results.tsv here (or $YAJNA_RUN_DIR). Works only under
# /flash/$USER/nix-probe and /ssd/$USER/nix-probe, which it removes again; never the NFS home.
set -uo pipefail
out=${YAJNA_RUN_DIR:-$(dirname "$0")}
hosts=("$@"); [ ${#hosts[@]} -eq 0 ] && hosts=(lgspark1 lgspark4 lgspark5 hex hal)
ssh_() { ssh -o BatchMode=yes -o ConnectTimeout=10 "$@"; }
tag=$(date +%s)

probe() { # $1 = tag shared by all hosts, to see whether they share one /flash
cat <<EOS
T=$1
EOS
cat <<'EOS'
sec() { printf '\n### %s\n' "$*"; }
res() { printf 'RESULT\t%s\t%s\n' "$1" "$2"; }
sec host; hostname -s; uname -m; id -un
sec "the mount"
findmnt -T /flash -no TARGET,SOURCE,FSTYPE,OPTIONS 2>&1
df -hT /flash 2>&1 | tail -1
res fstype "$(findmnt -T /flash -no FSTYPE 2>/dev/null || echo none)"
ls -ld /flash "/flash/$USER" 2>&1
sec "quota"
quota -s 2>&1 | head -8
command -v lfs >/dev/null && lfs quota -h -u "$USER" /flash 2>&1 | head -5
command -v mmlsquota >/dev/null && mmlsquota 2>&1 | head -5
getfattr -n ceph.quota.max_bytes "/flash/$USER" 2>/dev/null
D=/flash/$USER/nix-probe
mkdir -p "$D" || { res writable no; exit 0; }
res writable yes
sec "shared between hosts? (markers from this run)"
echo "$(hostname -s)" >"$D/marker-$T-$(hostname -s)"
sync; sleep 2
ls "$D" | grep "^marker-$T-" | sed "s/^marker-$T-//" | tr '\n' ' '; echo
sec "POSIX features Nix relies on"
cd "$D" || exit 0
echo x >f; ln f hard 2>/dev/null && res hardlink yes || res hardlink no
ln -s f sym 2>/dev/null && res symlink yes || res symlink no
mkdir ro && chmod 555 ro && { touch ro/x 2>/dev/null && res readonly-dir-enforced no || res readonly-dir-enforced yes; }; chmod 755 ro
touch -d '1970-01-01 00:00:01' f && res mtime-epoch "$(stat -c %Y f)"
echo A >Case; echo b >case; [ "$(cat Case)" = A ] && res case-sensitive yes || res case-sensitive no
setfattr -n user.t -v 1 f 2>/dev/null && res user-xattr yes || res user-xattr no
python3 - <<'PY'
import fcntl, os, sqlite3, time
def res(k, v): print(f"RESULT\t{k}\t{v}")
fd = os.open("lockfile", os.O_RDWR | os.O_CREAT)
try:
    fcntl.lockf(fd, fcntl.LOCK_EX | fcntl.LOCK_NB); res("fcntl-lock", "yes")
except OSError as e:
    res("fcntl-lock", f"no ({e.errno})")
try:
    fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB); res("flock", "yes")
except OSError as e:
    res("flock", f"no ({e.errno})")
for mode in ("wal", "truncate"):
    p = f"db-{mode}.sqlite"
    try:
        c = sqlite3.connect(p); got = c.execute(f"pragma journal_mode={mode}").fetchone()[0]
        c.execute("create table t(x)"); t = time.time()
        for i in range(200):
            c.execute("insert into t values (?)", (i,)); c.commit()
        res(f"sqlite-{mode}", f"{got}, 200 commits {time.time()-t:.2f}s"); c.close()
    except Exception as e:
        res(f"sqlite-{mode}", f"error {e}")
PY
sec "speed: /flash against local /ssd and the NFS home"
for base in "/flash/$USER/nix-probe" "/ssd/$USER/nix-probe" "$HOME/.nix-probe-tmp"; do
  [ -d "$(dirname "$base")" ] || continue
  mkdir -p "$base/speed" || continue
  name=$(echo "$base" | cut -d/ -f2); [ "$base" = "$HOME/.nix-probe-tmp" ] && name=home
  s=$(date +%s.%N); for i in $(seq 1 5000); do echo "$i" >"$base/speed/f$i"; done; sync
  e=$(date +%s.%N); res "small-files-5000-$name" "$(echo "$e - $s" | bc)s"
  s=$(date +%s.%N); cat "$base"/speed/f* >/dev/null; e=$(date +%s.%N); res "read-5000-$name" "$(echo "$e - $s" | bc)s"
  dd if=/dev/zero of="$base/speed/big" bs=1M count=1024 conv=fdatasync 2>&1 | tail -1 | sed "s/^/$name write: /"
  s=$(date +%s.%N); rm -rf "$base/speed"; e=$(date +%s.%N); res "rm-5000-$name" "$(echo "$e - $s" | bc)s"
done
rmdir "$HOME/.nix-probe-tmp" 2>/dev/null
EOS
}

cleanup() {
cat <<'EOS'
chmod -R u+w "/flash/$USER/nix-probe" "/ssd/$USER/nix-probe" 2>/dev/null
rm -rf "/flash/$USER/nix-probe" "/ssd/$USER/nix-probe" "$HOME/.nix-probe-tmp"
EOS
}

tsv=$out/results.tsv; printf 'host\tkey\tvalue\n' >"$tsv"
for h in "${hosts[@]}"; do
  f="$out/probe-$h.txt"; echo "== $h"
  ssh_ "$h" bash -s >"$f" 2>&1 < <(probe "$tag") || echo "ssh to $h failed" >>"$f"
  grep '^RESULT' "$f" | sed "s/^RESULT/$h/" >>"$tsv"
done
# the marker list again from the first host, now that every host has written one
first=${hosts[0]}
echo "markers seen from $first after all hosts: $(ssh_ "$first" "ls /flash/\$USER/nix-probe 2>/dev/null | grep '^marker-$tag-' | sed 's/^marker-$tag-//' | tr '\n' ' '")" | tee "$out/shared.txt"
for h in "${hosts[@]}"; do ssh_ "$h" bash -s < <(cleanup) >/dev/null 2>&1; done
column -t -s $'\t' "$tsv"
