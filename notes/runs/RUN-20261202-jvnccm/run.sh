#!/usr/bin/env bash
# EXP-20261202-jvnbcp: what an unprivileged user on lgspark1 (and lgspark2, if reachable)
# can use to put a Nix store at /nix/store, and where a persistent local store could live.
# Read-only on the sparks: it creates nothing except one probe file it removes again.
# Run from the repo root on a machine with ssh access to the sparks:
#   notes/runs/RUN-20261202-jvnccm/run.sh [host...]     (default: lgspark1 lgspark2)
set -uo pipefail
out=${YAJNA_RUN_DIR:-$(dirname "$0")}
hosts=("$@"); [ ${#hosts[@]} -eq 0 ] && hosts=(lgspark1 lgspark2)

probe() {
cat <<'EOS'
sec() { printf '\n### %s\n' "$*"; }
sec host; hostname -f; uname -srm; . /etc/os-release; echo "$PRETTY_NAME"; id
sec "/nix and the apt nix"
ls -ld /nix /nix/* /nix.old 2>&1; stat -c '%U:%G %a %n' /nix 2>&1
command -v nix && nix --version; systemctl is-active nix-daemon 2>&1
ls -l /nix/var/nix/daemon-socket 2>&1; getent group nix-users
sec "user namespaces"
for k in kernel.apparmor_restrict_unprivileged_userns kernel.unprivileged_userns_clone user.max_user_namespaces; do
  printf '%s = %s\n' "$k" "$(sysctl -n $k 2>&1)"; done
unshare -Ur true 2>&1 && echo "unshare -Ur: ok" || echo "unshare -Ur: FAILED"
sec "AppArmor profiles that grant userns (by attachment path)"
grep -lE '^\s*userns\b' /etc/apparmor.d/* 2>/dev/null | while read -r f; do
  printf '%s: %s\n' "$(basename "$f")" "$(grep -m1 -oE '^profile [^{]+' "$f")"; done
sec "AppArmor userns profiles whose program is installed"
grep -lE '^\s*userns\b' /etc/apparmor.d/* 2>/dev/null | while read -r f; do
  path=$(grep -m1 -oE '^profile [^ ]+ ("[^"]+"|[^ {]+)' "$f" | sed -E 's/^profile [^ ]+ //; s/"//g')
  case "$path" in /*@*|*/) continue;; esac
  [ -e "$path" ] && ls -l "$path"; done
dpkg -l 2>/dev/null | grep -iE '^ii +(charliecloud|lxc|podman|buildah|toybox|rootlesskit)' | awk '{print $2, $3}'
sec "local directories in detail"
findmnt -T /ssd -no TARGET,SOURCE,FSTYPE,OPTIONS; findmnt -T /raid -no TARGET,SOURCE,FSTYPE; findmnt -T /scratch -no TARGET,SOURCE,FSTYPE
ls -la /ssd | head; ls -la /var/tmp | head -5
cat /etc/tmpfiles.d/*.conf 2>/dev/null | grep -vE '^\s*(#|$)' | head
sec "setuid helpers: apptainer / singularity / fusermount / newuidmap"
for b in apptainer singularity fusermount fusermount3 newuidmap bwrap proot podman enroot; do
  p=$(command -v $b) && ls -l "$p" || echo "$b: not found"; done
for d in /usr/libexec/apptainer /usr/local/libexec/apptainer /opt/apptainer; do
  [ -d "$d" ] && find "$d" -name 'starter*' -exec ls -l {} \; ; done
for c in /etc/apptainer/apptainer.conf /usr/local/etc/apptainer/apptainer.conf /etc/singularity/singularity.conf; do
  [ -f "$c" ] && { echo "== $c"; grep -E '^(allow setuid|mount home|user bind control|enable overlay)' "$c"; }; done
module avail 2>&1 | grep -iE 'apptainer|singularity|proot' | head
sec "batch system"
for b in sbatch srun qsub; do command -v $b || echo "$b: not found"; done
sec "filesystems"
df -hT -x tmpfs -x devtmpfs -x squashfs -x overlay 2>&1
findmnt -no TARGET,FSTYPE,OPTIONS / /tmp /var/tmp /home "$HOME" /lmb/home 2>/dev/null
sec "user-writable local directories (not NFS)"
for d in /tmp /var/tmp /scratch /local /data /raid /mnt/* /opt /srv /ssd /nvme "/scratch/$USER" "/local/$USER" "/data/$USER"; do
  [ -d "$d" ] || continue
  fs=$(stat -f -c %T "$d" 2>/dev/null)
  if t=$(mktemp -d "$d/.nixprobe.XXXX" 2>/dev/null); then w=writable; rmdir "$t"; else w=no; fi
  printf '%-22s %-8s %-9s %s\n' "$d" "$fs" "$w" "$(stat -c '%U:%G %a' "$d")"
done
sec "tmpfiles rules for /tmp and /var/tmp"
grep -hE '^[^#].*(/tmp|/var/tmp)' /usr/lib/tmpfiles.d/*.conf /etc/tmpfiles.d/*.conf 2>/dev/null
systemctl is-enabled tmp.mount 2>&1
sec "network: caches and upstreams"
for u in https://cache.nixos.org/nix-cache-info https://nix-community.cachix.org/nix-cache-info https://cuda-maintainers.cachix.org/nix-cache-info https://github.com; do
  printf '%-55s %s\n' "$u" "$(curl -s -o /dev/null -w '%{http_code} %{time_total}s' --max-time 15 "$u")"; done
sec "GPU driver libraries"
ls -l /usr/lib/aarch64-linux-gnu/libcuda.so* 2>&1 | head -3; nvidia-smi --query-gpu=name,driver_version --format=csv,noheader 2>&1
EOS
}

for h in "${hosts[@]}"; do
  f="$out/probe-$h.txt"
  echo "== $h -> $f"
  if ssh -o BatchMode=yes -o ConnectTimeout=10 "$h" bash -s >"$f" 2>&1 < <(probe); then
    echo "ok"
  else
    echo "ssh to $h failed (exit $?)" | tee -a "$f"
  fi
done
