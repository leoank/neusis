#!/usr/bin/env bash
# EXP-20261202-mvs0hr: can a launchd agent on rogue mount the lab's Ceph SMB share unattended,
# with the password from the login keychain? Run on rogue as ank, from the repo root, after the
# agenix home secret mailMrclmb (the LMB account's password, declared in mail.nix) is decrypted;
# the password is never printed, never on a command line:
#   notes/runs/RUN-20261202-mvs1bz/run.sh     (PASSFILE= to use another file)
#
#   notes/runs/RUN-20261202-mvs1bz/run.sh            # 1-3 below, writes probe-<time>.txt
#   SHARE=<name> notes/runs/RUN-20261202-mvs1bz/run.sh   # pick the share to mount (default: the first listed that is not IPC$)
set -uo pipefail
out=${YAJNA_RUN_DIR:-$(dirname "$0")}
SRV=${SRV:-cephfs} U=${SMBUSER:-kumar}
f="$out/probe-$(/bin/date +%Y%m%d-%H%M).txt"
exec > >(tee "$f") 2>&1
sec() { printf '\n### %s\n' "$*"; }
uid=$(id -u)
mnt=$(mktemp -d /tmp/neusis-cephfs-probe.XXXX)
label=org.neusis.cephfs-probe
plist=$(mktemp /tmp/$label.XXXX).plist
cleanup() {
  /sbin/umount "$mnt" 2>/dev/null; rmdir "$mnt" 2>/dev/null
  launchctl bootout "gui/$uid/$label" 2>/dev/null; rm -f "$plist"
}
trap cleanup EXIT

sec "0. the agenix secret, copied into the login keychain through security -i (stdin, not argv)"
PASSFILE=${PASSFILE:-$(getconf DARWIN_USER_TEMP_DIR)agenix/mailMrclmb}
[ -r "$PASSFILE" ] || { echo "cannot read $PASSFILE"; exit 1; }
# security -i takes one command per line; the password goes in quoted, escaped for its parser
pw=$(sed 's/\\/\\\\/g; s/"/\\"/g' "$PASSFILE" | head -1)
printf 'add-internet-password -U -a %s -s %s -r "smb " -l "LMB cephfs" -T /sbin/mount_smbfs -T /usr/bin/smbutil -w "%s"\n' "$U" "$SRV" "$pw" | /usr/bin/security -i >/dev/null 2>&1
unset pw
/usr/bin/security find-internet-password -a "$U" -s "$SRV" 2>&1 | grep -E 'keychain:|"acct"|"srvr"|"ptcl"|"labl"' ||
  { echo "the keychain item was not created"; exit 1; }

sec "1. shares, listed without a prompt (-N: the password must come from the keychain)"
/usr/bin/smbutil view -N "//$U@$SRV" 2>&1 | tee "$out/.shares"
share=${SHARE:-$(awk 'NR>2 && $2 == "Disk" { print $1; exit }' "$out/.shares")}
rm -f "$out/.shares"
echo "share to mount: ${share:-none}"
[ -n "$share" ] || exit 1

sec "2. mount_smbfs from this shell, no prompt"
s=$(/bin/date +%s)
if /sbin/mount_smbfs -N "//$U@$SRV/$share" "$mnt" 2>&1; then
  echo "mounted in $(( $(/bin/date +%s) - s ))s"; mount | grep "$mnt"; /bin/df -h "$mnt" | tail -1
  ls "$mnt" | head -5; echo "entries: $(ls "$mnt" | wc -l)"
  echo probe >"$mnt/.neusis-probe-$$" && rm -f "$mnt/.neusis-probe-$$" && echo "write: ok"
  /sbin/umount "$mnt" && echo "unmounted"
else
  echo "mount_smbfs failed"
fi

sec "3. the same from a launchd agent (no terminal, the session's keychain)"
cat >"$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array>
    <string>/bin/sh</string><string>-c</string>
    <string>/sbin/mount_smbfs -N //$U@$SRV/$share $mnt &amp;&amp; echo MOUNTED &amp;&amp; ls $mnt | head -3; echo "exit \$?"</string>
  </array>
  <key>StandardOutPath</key><string>$mnt.out</string>
  <key>StandardErrorPath</key><string>$mnt.out</string>
  <key>RunAtLoad</key><true/>
</dict></plist>
EOF
launchctl bootstrap "gui/$uid" "$plist" 2>&1
for _ in $(seq 1 30); do grep -q '^exit' "$mnt.out" 2>/dev/null && break; /bin/sleep 1; done
cat "$mnt.out" 2>/dev/null; rm -f "$mnt.out"
mount | grep -q "$mnt" && echo "launchd mount: present" || echo "launchd mount: absent"
echo; echo "written: $f"
