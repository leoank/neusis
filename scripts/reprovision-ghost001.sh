#!/usr/bin/env bash
# Reprovision ghost001 from the current OCI base image, for its 1 GiB ESP: the instance was made
# from an image with a 249 MB one, which holds two ~90 MB aarch64 kernels and initrds, so every
# kernel update failed to install the bootloader ("No space left on device", 2026-12-11). Block
# storage stays at the Always Free 200 GB: the 100 GB boot volume is replaced by another 100 GB
# one, and the 100 GB /srv volume survives (docs/cloud/tutorial.md §7).
#
# Run it from the neusis checkout on rogue, NOT from a session that goes through ghost001 (the
# saarthi hub is down from step 2 until step 5):
#
#   scripts/reprovision-ghost001.sh [git ref]          (default: origin/testing-ghost001)
#
# Each step says what it does and stops on the first error; re-running skips a finished step
# (state in ~/.cache/neusis-reprovision/ghost001/done). Steps:
#   0. checks: the base image with the 1 GiB ESP is imported, the system to deploy is in
#      rogue's store (built while ghost001 still existed, as rogue has no other aarch64-linux
#      builder), and the plan replaces only the instance (and what hangs off it)
#   1. on ghost001: stop the stateful services and save their state from the root disk to
#      /srv/reprovision/ghost001-state.tar (nitya with its CA and tailnet identity, grafana,
#      ntfy, nitya-token-probe, ank's sandhi identity). Not tailscaled's: the new instance joins
#      runxi with its auth key and force-claims the name, as at any bootstrap.
#   2. replace the instance (apply -replace=oci_core_instance.ghost001)
#   3. bootstrap: host key from fleet/secrets/bootstrap/ghost001, then switch to the system
#      from step 0
#   4. restore the saved state, then reboot (so the kernel host name is ghost001)
#   5. smoke checks
set -euo pipefail

REF=${1:-origin/testing-ghost001}
HOST=ghost001
C=~/.cache/neusis-reprovision/$HOST
DONE=$C/done
mkdir -p "$C"; touch "$DONE"
repo=$(git rev-parse --show-toplevel)
cd "$repo"

say() { printf '\n== %s\n' "$*"; }
done_() { grep -qx "$1" "$DONE"; }
mark() { echo "$1" >>"$DONE"; }
# ssh pinned to ghost001's host key from the machine registry (the bootstrap installs that key),
# by name and by IP, whatever rogue's known_hosts holds for either
KH=$C/known_hosts
S=(-o BatchMode=yes -o ConnectTimeout=15 -o StrictHostKeyChecking=yes -o UserKnownHostsFile="$KH")
r() { ssh "${S[@]}" "root@$HOST" "$@"; }

# the source, as a path flake extracted from the ref, so the bootstrap evaluates exactly the
# system built in step 0 (and nothing uncommitted in this checkout)
git fetch -q origin
rev=$(git rev-parse "$REF")
SRC=$C/src-${rev:0:12}
if [ ! -d "$SRC" ]; then
  mkdir -p "$SRC"; git archive "$rev" | tar -x -C "$SRC"
fi
FLAKE="path:$SRC"
key=$(nix eval --raw "$FLAKE#neusis.machines.$HOST.hostPubkey")
STATE=(/var/lib/nitya /var/lib/grafana /var/lib/private/ntfy-sh /var/lib/private/nitya-token-probe /home/ank/.local/state/sandhi)
SERVICES=(nitya-server nitya-token-probe.timer nitya-token-probe grafana ntfy-sh)
# the instance's public IP (reserved, so it survives the replacement) from the stack's output
ip_of() {
  nix run .#oci-anklab.terraform -- output -json 2>/dev/null |
    python3 -c 'import json,sys; print(json.load(sys.stdin)["instances"]["value"]["'"$HOST"'"]["public_ip"])'
}
printf '%s %s\n%s %s\n' "$HOST" "$key" "$(ip_of)" "$key" >"$KH"

say "0. checks (source $REF = ${rev:0:12})"
sys=$(nix eval --raw "$FLAKE#nixosConfigurations.$HOST.config.system.build.toplevel")
nix path-info "$sys" >/dev/null 2>&1 || {
  echo "the system $sys is not in rogue's store; build it while ghost001 exists:"
  echo "  nix build '$FLAKE#nixosConfigurations.$HOST.config.system.build.toplevel'"
  exit 1
}
echo "system ${sys##*/} is in the store"
if ! done_ replaced; then
  nix run .#oci-anklab.terraform -- plan -no-color -replace=oci_core_instance.$HOST >"$C/plan.txt" 2>&1 || {
    tail -20 "$C/plan.txt"; exit 1
  }
  grep -E '^\s+# ' "$C/plan.txt" | sed 's/^ *//'
  grep -E '^Plan:' "$C/plan.txt"
  if grep -E '# .* will be destroyed|must be replaced' "$C/plan.txt" | grep -vE 'oci_core_instance\.'"$HOST"'|oci_core_volume_attachment\.'"$HOST"'|oci_core_public_ip\.'"$HOST" | grep -q .; then
    echo "the plan replaces or destroys more than the instance and its attachments: stopping ($C/plan.txt)"
    exit 1
  fi
  read -r -p "replace $HOST as planned above? [yes/N] " a
  [ "$a" = yes ] || exit 1
fi

if ! done_ saved; then
  say "1. save the root disk's state to /srv"
  r "set -e
     mountpoint -q /srv
     systemctl stop ${SERVICES[*]} || true
     mkdir -p /srv/reprovision
     tar -cpf /srv/reprovision/$HOST-state.tar ${STATE[*]}
     sha256sum /srv/reprovision/$HOST-state.tar > /srv/reprovision/$HOST-state.tar.sha256
     sync
     ls -la /srv/reprovision"
  mark saved
fi

if ! done_ replaced; then
  say "2. replace the instance"
  nix run .#oci-anklab.terraform -- apply -no-color -auto-approve -replace=oci_core_instance.$HOST
  ssh-keygen -R "$HOST" >/dev/null 2>&1 || true
  mark replaced
fi

if ! done_ bootstrapped; then
  say "3. bootstrap (host key, then switch to ${sys##*/})"
  nix develop -c neusis machine bootstrap "$HOST" --host-keys fleet/secrets/bootstrap --flake "$SRC" --ip "$(ip_of)"
  mark bootstrapped
fi

if ! done_ restored; then
  say "4. restore the state, then reboot"
  t=root@$(ip_of)
  ssh "${S[@]}" "$t" "set -e
     mountpoint -q /srv
     cd /srv/reprovision && sha256sum -c $HOST-state.tar.sha256
     systemctl stop ${SERVICES[*]} || true
     # by owner name: the new system may have allocated other numeric ids
     tar -xpf /srv/reprovision/$HOST-state.tar -C /
     # ank's sandhi runs as ank's user service; restart it on the restored identity at reboot
     systemd-run --on-active=5 systemctl reboot"
  mark restored
  echo "rebooting; waiting for it to come back"
  sleep 60
  for _ in $(seq 40); do ssh "${S[@]}" "$t" true 2>/dev/null && break; sleep 15; done
fi

say "5. smoke checks"
ssh "${S[@]}" "root@$(ip_of)" '
  echo "host name: $(hostname)"
  df -h /boot | tail -1
  echo "failed units: $(systemctl --failed --no-legend | wc -l)"; systemctl --failed --no-legend
  for s in saarthi-hub nitya-server grafana ntfy-sh tailscaled tailscale-relay-leoank comin cloudflared-tunnel; do
    printf "%-24s %s\n" "$s" "$(systemctl is-active $s)"; done
  tailscale status --self --peers=false 2>&1 | head -1
  ls /run/agenix | wc -l'
echo
echo "done. The saved state stays in /srv/reprovision on $HOST until you remove it."
echo "comin takes over from here (testing-ghost001 while it is ahead of deploy/stable)."
