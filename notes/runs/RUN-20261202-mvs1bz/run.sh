#!/usr/bin/env bash
# EXP-20261202-mvs0hr: can rogue mount the lab's Ceph SMB share unattended, from a launchd agent,
# with the password only in an agenix secret? Run on rogue as ank, from the repo root:
#   SRV=<the Ceph SMB gateway, cephfs in the lab domain> notes/runs/RUN-20261202-mvs1bz/run.sh   (PASSFILE= for another secret file)
#
# The method (second version, after `mount_smbfs -N` with a keychain copy was rejected): macOS's
# own mounter through AppleScript, `mount volume "smb://…" as user name … with password …`,
# with the script fed to `osascript -` on stdin, so the password is on no command line and in
# no keychain; it lives only in the decrypted agenix file. The share is cephfs, the directory
# kumar, the user kumar with no domain (as on curiosity, where mount.cifs used the same).
# Every existing mount of the gateway is unmounted first, so no open session can authenticate
# for it (the 19:22 run of the first version was confounded that way).
set -uo pipefail
out=${YAJNA_RUN_DIR:-$(dirname "$0")}
SRV=${SRV:?set SRV to the lab Ceph SMB gateway (cephfs in the lab domain)} U=${SMBUSER:-kumar} SHAREPATH=${SHAREPATH:-cephfs/kumar}
PASSFILE=${PASSFILE:-$(getconf DARWIN_USER_TEMP_DIR)agenix/mailMrclmb}
vol=/Volumes/${SHAREPATH##*/}
f="$out/probe-$(/bin/date +%Y%m%d-%H%M%S).txt"
exec > >(tee "$f") 2>&1
sec() { printf '\n### %s\n' "$*"; }
uid=$(id -u) label=org.neusis.cephfs-probe
plist=$(mktemp -d /tmp/$label.XXXX)/$label.plist
mounted() { mount | grep -q " on $vol (smbfs"; }
unmount_all() {
  mount | awk -v s="@$SRV/" '$0 ~ /smbfs/ && index($1, s) { print $3 }' | while read -r m; do
    /sbin/umount "$m" && echo "unmounted $m"; done
}

# the mount command, as the module will run it: reads the secret, pipes AppleScript to osascript
mountcmd=$(cat <<EOS
pw=\$(head -1 '$PASSFILE' | sed 's/\\\\/\\\\\\\\/g; s/"/\\\\"/g')
printf 'try\\nmount volume "smb://$SRV/$SHAREPATH" as user name "$U" with password "%s"\\nreturn "MOUNTED " & result\\non error e number n\\nreturn "ERROR " & n & " " & e\\nend try\\n' "\$pw" | /usr/bin/osascript -
EOS
)

sec "0. the secret (never printed), no keychain item, no open session"
[ -r "$PASSFILE" ] && echo "readable: $PASSFILE" || { echo "cannot read $PASSFILE"; exit 1; }
/usr/bin/security find-internet-password -s "$SRV" >/dev/null 2>&1 && echo "keychain: an item for $SRV exists" || echo "keychain: no item for $SRV"
unmount_all; /bin/sleep 2

sec "1. mount from this shell"
s=$(/bin/date +%s); bash -c "$mountcmd"; echo "took $(( $(/bin/date +%s) - s ))s"
if mounted; then
  echo "entries: $(ls "$vol" | wc -l)"; echo probe >"$vol/.neusis-probe-$$" && rm -f "$vol/.neusis-probe-$$" && echo "write: ok"
fi
unmount_all; /bin/sleep 2

sec "2. the same from a launchd agent in the GUI session"
cat >"$plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>Label</key><string>$label</string>
  <key>ProgramArguments</key><array><string>/bin/bash</string><string>-c</string>
    <string>$(printf '%s' "$mountcmd" | sed 's/&/\&amp;/g; s/</\&lt;/g; s/>/\&gt;/g')</string></array>
  <key>StandardOutPath</key><string>$plist.out</string>
  <key>StandardErrorPath</key><string>$plist.out</string>
  <key>RunAtLoad</key><true/>
</dict></plist>
EOF
launchctl bootstrap "gui/$uid" "$plist" 2>&1
for _ in $(seq 1 45); do mounted && break; grep -q ERROR "$plist.out" 2>/dev/null && break; /bin/sleep 1; done
echo "agent said: $(cat "$plist.out" 2>/dev/null)"
mounted && { echo "launchd mount: present"; echo "entries: $(ls "$vol" | wc -l)"; } || echo "launchd mount: absent"
launchctl bootout "gui/$uid/$label" 2>/dev/null; rm -rf "$(dirname "$plist")"
/usr/bin/security find-internet-password -s "$SRV" >/dev/null 2>&1 && echo "keychain afterwards: an item exists" || echo "keychain afterwards: none"
echo; echo "the launchd mount is left in place at $vol (if present)"
echo "written: $f"
