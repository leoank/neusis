#!/usr/bin/env bash
# Check rogue after a comin deploy that adds (expect=present) or removes (expect=absent)
# /etc/neusis-race-probe: the deploy changes nix-darwin's /etc file list, so the switch
# reloads org.nixos.activate-system, whose boot activation reads the system profile.
# Usage: check.sh present|absent   (on rogue, after comin reports the deploy)
set -euo pipefail
expect=${1:?present or absent}
deployed=$(comin status 2>/dev/null | awk '/Deployer/{d=1} d&&/Outpath/{print $2; exit}')
current=$(readlink -f /run/current-system)
boot=$(readlink -f /nix/var/nix/profiles/system)
static=$(readlink -f /etc/static)
plist_start=$(grep -o '/nix/store/[^ <]*-activate-system-start' /Library/LaunchDaemons/org.nixos.activate-system.plist)
system_start=$(grep -o '/nix/store/[^ <"]*-activate-system-start' "$deployed/Library/LaunchDaemons/org.nixos.activate-system.plist" || true)
if [ -e /etc/neusis-race-probe ]; then probe=present; else probe=absent; fi
echo "deployed $deployed"; echo "current  $current"; echo "boot     $boot"
echo "static   $static (system etc $(readlink -f "$deployed/etc"))"
echo "probe    $probe (expected $expect)"
echo "activate-system-start loaded $plist_start, system's $system_start"
grep -n 'pointing the system profile\|activation failed' /var/log/comin.log | tail -2
ok=true
[ "$current" = "$deployed" ] || ok=false
[ "$boot" = "$deployed" ] || ok=false
[ "$static" = "$(readlink -f "$deployed/etc")" ] || ok=false
[ "$probe" = "$expect" ] || ok=false
[ "$plist_start" = "$system_start" ] || ok=false
echo "===RESULT=== {\"expect\": \"$expect\", \"probe\": \"$probe\", \"current_is_deployed\": $([ "$current" = "$deployed" ] && echo true || echo false), \"boot_is_deployed\": $([ "$boot" = "$deployed" ] && echo true || echo false), \"etc_is_deployed\": $([ "$static" = "$(readlink -f "$deployed/etc")" ] && echo true || echo false), \"consistent\": $ok}"
