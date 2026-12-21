#!/usr/bin/env bash
# EXP-20261221-dh6e6d: can rogue reach and mount the lab's Istore, teraraid and cephfs2 SMB shares?
# Run on rogue as ank, from the repo root:
#   DOMAIN=<the lab's internal domain> notes/runs/RUN-20261221-ecmzca/run.sh reach|mount
# The domain is passed in, not written here (no internal names in the notebook). Addresses are
# never printed: only whether each name resolves and whether Tailscale holds a route for it.
# `mount` uses macOS's mounter through AppleScript on stdin, the password read from the agenix
# file (PASSFILE), as the smb-mount module does; nothing secret reaches argv or the output.
set -uo pipefail
out=${YAJNA_RUN_DIR:-$(dirname "$0")}
DOMAIN=${DOMAIN:?set DOMAIN to the lab internal domain}
U=${SMBUSER:-kumar}
PASSFILE=${PASSFILE:-$HOME/.config/mail/mailMrclmb}
phase=${1:-reach}
f="$out/$phase-$(/bin/date +%Y%m%d-%H%M%S).txt"
exec > >(tee "$f") 2>&1
# short server name -> role; cephfs is the control (it works today)
servers="cephfs istore nfs1 cephfs2 cephfs-cifs1"

reach() {
  local routes; routes=$(tailscale status --json 2>/dev/null | /usr/bin/python3 -c '
import json,sys
d=json.load(sys.stdin); r=set()
for p in (d.get("Peer") or {}).values():
    for a in (p.get("PrimaryRoutes") or []): r.add(a)
print("\n".join(sorted(r)))')
  for s in $servers; do
    h="$s.$DOMAIN"
    ip=$(/usr/bin/dscacheutil -q host -a name "$h" 2>/dev/null | awk '/^ip_address:/{print $2; exit}')
    if [ -z "$ip" ]; then printf '%-13s resolve=no\n' "$s"; continue; fi
    if printf '%s\n' "$routes" | grep -qx "$ip/32"; then rt=yes; else rt=no; fi
    if /usr/bin/nc -z -G 5 "$ip" 445 >/dev/null 2>&1; then p445=open; else p445=no-answer; fi
    printf '%-13s resolve=yes route32=%s tcp445=%s\n' "$s" "$rt" "$p445"
  done
}

trymount() { # server share/path writable(yes|no)
  local s=$1 sp=$2 w=$3 h="$1.$DOMAIN" vol res
  vol=/Volumes/${sp##*/}
  res=$( { pw=$(head -1 "$PASSFILE" | sed 's/\\/\\\\/g; s/"/\\"/g')
    printf 'try\nmount volume "smb://%s/%s" as user name "%s" with password "%s"\nreturn "MOUNTED"\non error e number n\nreturn "ERROR " & n & " " & e\nend try\n' "$h" "$sp" "$U" "$pw"; } | /usr/bin/osascript - 2>&1)
  local dir; dir=$(/sbin/mount | awk -v s="@$h/" 'index(tolower($1), tolower(s)) && /smbfs/ {print $3; exit}')
  printf '%-13s %-28s %s' "$s" "$sp" "$res"
  if [ -n "$dir" ]; then
    printf ' entries=%s' "$(ls "$dir" 2>/dev/null | wc -l | tr -d ' ')"
    if [ "$w" = yes ]; then
      if echo probe > "$dir/.neusis-probe-$$" 2>/dev/null && rm -f "$dir/.neusis-probe-$$"; then printf ' write=ok'; else printf ' write=fail'; fi
    fi
    /sbin/umount "$dir" 2>/dev/null || /usr/sbin/diskutil unmount "$dir" >/dev/null 2>&1
  fi
  echo
}

case $phase in
  reach) echo "### reach (no credentials)"; reach ;;
  mount)
    [ -r "$PASSFILE" ] || { echo "cannot read the password file"; exit 1; }
    echo "### mount (the password from the agenix file, on stdin)"
    trymount cephfs  cephfs/kumar yes            # control
    trymount istore  science-data-home yes       # one's own folder, created on first login
    trymount nfs1    teraraid3/kumar yes         # made on hex 2026-12-21 (Ank chose teraraid3)
    trymount cephfs2 cephfs2/kumar yes
    trymount cephfs2 cephfs/kumar yes            # in case the gateway names it as the first
    trymount cephfs  cephfs2/kumar yes           # does the first gateway serve cephfs2 too?
    ;;
  both) # cephfs/kumar and cephfs2/kumar at once: both want /Volumes/kumar
    [ -r "$PASSFILE" ] || { echo "cannot read the password file"; exit 1; }
    echo "### both mounted at once"
    for sp in cephfs/kumar cephfs2/kumar; do
      h=cephfs.$DOMAIN; [ "$sp" = cephfs2/kumar ] && h=cephfs2.$DOMAIN
      { pw=$(head -1 "$PASSFILE" | sed 's/\\/\\\\/g; s/"/\\"/g')
        printf 'try\nmount volume "smb://%s/%s" as user name "%s" with password "%s"\nreturn "MOUNTED"\non error e number n\nreturn "ERROR " & n & " " & e\nend try\n' "$h" "$sp" "$U" "$pw"; } | /usr/bin/osascript - 2>&1
    done
    /sbin/mount | awk '/smbfs/ {print $1, "on", $3}' | sed "s/\.$DOMAIN//g"
    /sbin/mount | awk -v d=".$DOMAIN/" '/smbfs/ && index($1, d) {print $3}' | while read -r m; do /sbin/umount "$m"; done
    ;;
  *) echo "usage: $0 reach|mount|both"; exit 2 ;;
esac
