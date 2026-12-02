#!/usr/bin/env bash
# EXP-20261202-gzgcaw: the deskflow service on the machine this runs on, after its home was
# activated with neusis.deskflow. Run as ank, on rogue and on curiosity:
#   bash run.sh            what the service, its files and its log say
#   bash run.sh switch     also switches to the other layout and back
# The rest is by hand (the RUN page's checklist): the Accessibility grant on rogue, GNOME's
# remote-interaction prompt on curiosity, moving the pointer across.
set -uo pipefail
dir="${XDG_CONFIG_HOME:-$HOME/.config}/deskflow"
echo "== $(hostname) $(date -u +%FT%TZ)"
deskflow-switch
echo "-- files"
ls -l "$dir" "$dir/tls"
readlink "$dir/Deskflow.conf"
echo "-- fingerprint: $(deskflow-switch fingerprint)"
echo "-- service"
if [ "$(uname)" = Darwin ]; then
  launchctl print "gui/$(id -u)/org.nix-community.home.deskflow" | grep -E "state =|pid =|last exit"
  tail -n 30 "$HOME/Library/Logs/deskflow.log"
else
  systemctl --user status deskflow.service --no-pager | head -12
  journalctl --user -u deskflow.service -n 30 --no-pager
fi
if [ "${1:-}" = switch ]; then
  was=$(cat "$dir/active")
  other=$(ls "$dir/profiles" | grep -vx "$was" | head -1)
  echo "-- switch $was -> $other -> $was"
  deskflow-switch "$other" && sleep 3 && readlink "$dir/Deskflow.conf"
  deskflow-switch "$was" && sleep 3 && readlink "$dir/Deskflow.conf"
fi
