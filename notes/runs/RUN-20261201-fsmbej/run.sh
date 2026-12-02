#!/usr/bin/env bash
# EXP-20261201-fsf3ac: does a TPM2 key slot on PCR 7 (with and without a PIN) unlock LUKS2 on
# curiosity, and does PCR 7 stay the same across reboots and Windows boots?
#
# Run as root on curiosity (installed, before the TPM slot goes on the real disk; or live, with
# SPARKDATA plugged in), in a shell that has cryptsetup:
#   nix shell nixpkgs#cryptsetup -c bash run.sh enroll   # step 1: enroll, unlock, read PCRs
#   nix shell nixpkgs#cryptsetup -c bash run.sh pcrs     # steps 2, 3: read PCRs, compare PCR 7
# Touches no disk: the LUKS2 volumes are 64 MiB files in /tmp, removed at the end. The TPM keeps
# no new object (the sealed key lives in the LUKS2 header), apart from the storage root key
# systemd creates at 0x81000001 if none is there yet.
set -euo pipefail
mode=${1:?usage: run.sh enroll|pcrs}
[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
command -v cryptsetup >/dev/null || { echo "cryptsetup not on PATH (nix shell nixpkgs#cryptsetup)" >&2; exit 1; }

# The readings must outlive the reboots between the steps: on the installed system its disk
# keeps them; on the live disk only SPARKDATA does.
if [ "$(findmnt -no FSTYPE /)" = tmpfs ]; then
  out=/mnt/sparkdata/runs/RUN-20261201-fsmbej
else
  out=/var/lib/neusis-runs/RUN-20261201-fsmbej
fi
mkdir -p "$out"
stamp=$(date -u +%Y%m%dT%H%M%SZ)
log="$out/$stamp-$mode.txt"
exec > >(tee "$log") 2>&1

pcrs() {
  systemd-analyze pcrs 0 1 2 3 4 5 6 7 > "$out/$stamp-pcrs.txt"
  cat "$out/$stamp-pcrs.txt"
}
pcr7() { awk '$1 == "7" || $1 == "secure-boot-policy" {print $NF}' "$1" | head -1; }

echo "== $stamp $mode on $(hostname), BIOS $(cat /sys/class/dmi/id/bios_version)"
echo "SecureBoot=$(od -An -t u1 /sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c | awk '{print $NF}')"
systemd-cryptenroll --tpm2-device=list
pcrs

if [ "$mode" = enroll ]; then
  work=$(mktemp -d)
  trap 'for n in plain pin; do cryptsetup close "exp-tpm-$n" 2>/dev/null || :; done; rm -rf "$work"' EXIT
  # No trailing newline: cryptsetup --key-file keeps it as part of the key, $PASSWORD drops it.
  head -c 32 /dev/urandom | base64 | tr -d '\n' > "$work/pass"
  result() { echo "  $1: $2"; eval "r_$1=$2"; }

  for v in plain pin; do
    f="$work/$v.img"
    truncate -s 64M "$f"
    cryptsetup luksFormat --type luks2 --batch-mode --key-file "$work/pass" "$f"
    echo "-- enroll $v"
    if [ "$v" = pin ]; then
      PASSWORD=$(cat "$work/pass") NEWPIN=4826 \
        systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 --tpm2-with-pin=yes "$f" \
        && result enroll_$v ok || result enroll_$v fail
    else
      PASSWORD=$(cat "$work/pass") \
        systemd-cryptenroll --tpm2-device=auto --tpm2-pcrs=7 "$f" \
        && result enroll_$v ok || result enroll_$v fail
    fi
    cryptsetup luksDump "$f" | sed -n '/Tokens:/,/Digests:/p'
  done

  # The initrd's path: systemd-cryptsetup with tpm2-device=auto, no password at hand.
  echo "-- unlock plain as the initrd does"
  systemd-cryptsetup attach exp-tpm-plain "$work/plain.img" - tpm2-device=auto,headless=true \
    && result unlock_plain ok || result unlock_plain fail
  systemd-cryptsetup detach exp-tpm-plain 2>/dev/null || :

  # With a PIN: unseal through the TPM to add a password slot (proves the unseal; the
  # initrd asks for the PIN on the console instead).
  echo "-- unlock pin with the right PIN"
  PIN=4826 NEWPASSWORD=probe systemd-cryptenroll --unlock-tpm2-device=auto --password "$work/pin.img" \
    && result unlock_pin ok || result unlock_pin fail
  echo "-- unlock pin with a wrong PIN (must fail; one try, well inside the TPM's lockout)"
  PIN=0000 NEWPASSWORD=probe2 systemd-cryptenroll --unlock-tpm2-device=auto --password "$work/pin.img" \
    && result wrong_pin unlocked || result wrong_pin refused

  echo "===RESULT=== {\"enroll_plain\":\"$r_enroll_plain\",\"enroll_pin\":\"$r_enroll_pin\",\"unlock_plain\":\"$r_unlock_plain\",\"unlock_pin\":\"$r_unlock_pin\",\"wrong_pin\":\"$r_wrong_pin\",\"pcr7\":\"$(pcr7 "$out/$stamp-pcrs.txt")\"}"
else
  first=$(ls "$out"/*-pcrs.txt | head -1)
  now="$out/$stamp-pcrs.txt"
  a=$(pcr7 "$first"); b=$(pcr7 "$now")
  echo "PCR 7 first ($(basename "$first")): $a"
  echo "PCR 7 now: $b"
  [ "$a" = "$b" ] && same=yes || same=no
  echo "===RESULT=== {\"pcr7_same\":\"$same\",\"pcr7\":\"$b\",\"first\":\"$(basename "$first")\"}"
fi
