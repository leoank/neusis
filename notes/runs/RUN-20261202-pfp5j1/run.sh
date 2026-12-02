#!/usr/bin/env bash
# EXP-20261202-pfp5z8, first run: what the SLURM submit hosts (hex, hal, max) and one compute
# node offer for Nix without root. Read-only, plus at most one tiny job (1 CPU, 2 min, the cpu
# partition) that runs the same probe on a node, if SLURM accepts kumar's jobs.
# From the repo root on rogue:  notes/runs/RUN-20261202-pfp5j1/run.sh [submit-host...]
# Writes probe-<host>.txt, slurm.txt and probe-node.txt here (or $YAJNA_RUN_DIR); addresses and
# the lab's internal domain are stripped from what it keeps.
set -uo pipefail
out=${YAJNA_RUN_DIR:-$(dirname "$0")}
hosts=("$@"); [ ${#hosts[@]} -eq 0 ] && hosts=(hex hal max)
redact() { sed -E 's/\b[0-9]{1,3}(\.[0-9]{1,3}){3}\b/<addr>/g; s/\.lmb\.internal//g; s/dc=internal/dc=<internal>/g'; }

probe() {
cat <<'EOS'
sec() { printf '\n### %s\n' "$*"; }
sec host; hostname -s; uname -srm; . /etc/os-release 2>/dev/null; echo "$PRETTY_NAME"; nproc; free -g | awk 'NR==2{print $2 " GiB RAM"}'
sec "user namespaces"
for k in kernel.unprivileged_userns_clone user.max_user_namespaces kernel.apparmor_restrict_unprivileged_userns; do
  printf '%s = %s\n' "$k" "$(cat /proc/sys/${k//.//} 2>/dev/null || echo n/a)"; done
getenforce 2>/dev/null | sed 's/^/selinux: /'
unshare -Ur true 2>&1 && echo "unshare -Ur: ok" || echo "unshare -Ur: FAILED"
unshare -Urm sh -c 'mkdir -p /tmp/.u$$ && mount -t tmpfs none /tmp/.u$$ && echo "mount in userns: ok"; umount /tmp/.u$$ 2>/dev/null; rmdir /tmp/.u$$' 2>&1 | tail -1
sec "containers and nix"
for b in apptainer singularity podman bwrap proot nix; do p=$(command -v $b) && ls -l "$p" || echo "$b: not found"; done
ls -ld /nix 2>&1
module avail 2>&1 | grep -iE 'apptainer|singularity|nix' | head -3
sec "local and shared storage"
for d in /ssd /tmp /scratch /cephfs /flash "$HOME"; do
  [ -d "$d" ] || continue
  printf '%-10s %-8s %s\n' "$d" "$(stat -f -c %T "$d" 2>/dev/null)" "$(df -h "$d" 2>/dev/null | awk 'NR==2{print $2" total, "$4" free"}')"
done
ls -ld /ssd /scratch/$USER /cephfs/$USER 2>&1
sec "network"
for u in https://cache.nixos.org/nix-cache-info https://github.com https://cache.nixos-cuda.org/nix-cache-info; do
  printf '%-48s %s\n' "$u" "$(curl -s -o /dev/null -m 10 -w '%{http_code} %{time_total}s' "$u")"; done
sec "gpus"
nvidia-smi --query-gpu=name,driver_version,compute_cap --format=csv,noheader 2>&1 | head -2
EOS
}

for h in "${hosts[@]}"; do
  ssh -o BatchMode=yes -o ConnectTimeout=10 "$h" bash -s < <(probe) 2>&1 | redact >"$out/probe-$h.txt"
  echo "== $h: $(sed -n 3,4p "$out/probe-$h.txt" | tr '\n' ' ')"
done

# SLURM: does it know kumar, and may kumar submit?
H=${hosts[0]}
ssh -o BatchMode=yes "$H" 'sinfo -s 2>&1 | head -8; echo; sacctmgr -n show assoc user=$USER format=cluster,account,partition,qos 2>&1 | head -5; echo; squeue -u $USER 2>&1 | head -3' 2>&1 | redact >"$out/slurm.txt"
cat "$out/slurm.txt"

# one tiny job on a cpu node: the same probe, 1 CPU, 2 minutes
ssh -o BatchMode=yes "$H" "srun -p cpu -c 1 -t 2 --mem=1G -J nix-probe bash -s" < <(probe) 2>&1 | redact >"$out/probe-node.txt"
echo "== node: $(sed -n 1,6p "$out/probe-node.txt" | tr '\n' ' ' | cut -c1-200)"
