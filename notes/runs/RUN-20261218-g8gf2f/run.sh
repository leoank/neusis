#!/usr/bin/env bash
# RUN-20261218-g8gf2f (EXP-20261218-g76ptd): does Nix read `builders = @file` fresh on each
# build, use every `@file` of `@A;@B`, and trust a line's host-key column? Run on rogue from the
# neusis repo root, as a trusted user. Nothing on the machine is changed: the builders files are
# in a temporary directory and passed per command with --builders; --max-jobs 0 keeps builds
# off rogue. Uses rogue's /etc/nix/remote-build-key and the builders' real host keys.
set -uo pipefail
here=$(cd "$(dirname "$0")" && pwd)
log=$here/run.log
: >"$log"
dir=$(mktemp -d)
A=$dir/A
B=$dir/B
key=/etc/nix/remote-build-key
SPIRIT_IP=${SPIRIT_IP:-100.107.101.71}
spirit_pub=$(awk '$1=="spirit"{print $2" "$3}' /etc/ssh/ssh_known_hosts)
ghost_pub=$(awk '$1=="ghost001"{print $2" "$3}' /etc/ssh/ssh_known_hosts)
b64() { printf '%s' "$1" | base64 | tr -d '\n'; }
line() { echo "ssh-ng://$1 $2 $key 2 1 - - ${3:--}"; }

obs() { echo "OBS $*" | tee -a "$log"; }
probe() { # label builders system
  local label=$1 builders=$2 sys=$3 t0 out rc on
  t0=$(date +%s)
  out=$(nix build --no-link --max-jobs 0 --builders "$builders" --impure --expr \
    "derivation { name = \"runtime-builders-probe\"; system = \"$sys\"; builder = \"/bin/sh\"; args = [ \"-c\" \"echo $RANDOM$RANDOM > \$out\" ]; }" 2>&1)
  rc=$?
  on=$(printf '%s\n' "$out" | grep -o "on 'ssh-ng://[^']*'" | head -1)
  printf '%s\n' "== $label" "$out" >>"$log"
  obs "$label rc=$rc s=$(( $(date +%s) - t0 )) ${on:-$(printf '%s\n' "$out" | grep -E 'error|Host key|denied' | head -1 | cut -c1-160)}"
}

# H1: one file, edited between builds
line ank@spirit x86_64-linux >"$A"
probe "A=spirit x86" "@$A" x86_64-linux
probe "A=spirit aarch64" "@$A" aarch64-linux
line nixremote@ghost001 aarch64-linux >>"$A"
probe "A+=ghost001 aarch64" "@$A" aarch64-linux
line ank@oppy x86_64-linux >"$A"
probe "A=oppy x86" "@$A" x86_64-linux
probe "A=oppy aarch64" "@$A" aarch64-linux

# H2: two files and a missing one
line ank@spirit x86_64-linux >"$A"
line nixremote@ghost001 aarch64-linux >"$B"
probe "A;B x86" "@$A;@$B;@$dir/missing" x86_64-linux
probe "A;B aarch64" "@$A;@$B;@$dir/missing" aarch64-linux

# H3: spirit by tailnet IP, which root's known_hosts does not list
line "ank@$SPIRIT_IP" x86_64-linux >"$A"
probe "ip, no key" "@$A" x86_64-linux
line "ank@$SPIRIT_IP" x86_64-linux "$(b64 "$spirit_pub")" >"$A"
probe "ip, right key" "@$A" x86_64-linux
line "ank@$SPIRIT_IP" x86_64-linux "$(b64 "$ghost_pub")" >"$A"
probe "ip, wrong key" "@$A" x86_64-linux

rm -rf "$dir"
gzip -f "$log"
