# On curiosity: Brave with a throwaway profile on a virtual screen. $1 = condition
set -u
c=$1; d=$PWD/$c; mkdir -p $d/p/Default; n=$2; export DISPLAY=:$n
unset DBUS_SESSION_BUS_ADDRESS WAYLAND_DISPLAY
brave=$(readlink -f "$(command -v brave)")
bind=(); 
if [ "$c" = policy ]; then
  bind+=(--tmpfs /etc); for e in /etc/*; do [ -r "$e" ] && bind+=(--ro-bind "$e" "$e"); done
  bind+=(--ro-bind "$PWD/policy.json" /etc/brave/policies/managed/neusis.json)
fi
Xvfb :$n -screen 0 1900x1000x24 >/dev/null 2>&1 & x=$!
sleep 1
run() { bwrap --dev-bind / / "${bind[@]}" "$brave" --ozone-platform=x11 --no-sandbox --user-data-dir=$d/p --no-first-run --no-default-browser-check --password-store=basic --window-size=1400,900 --window-position=0,0 "$@" >>$d/log 2>&1; }
if [ "$c" != fresh ]; then
  # the profile exists already, as on a machine in use: made by Brave, closed, then merged into
  run about:blank & sleep 12; pkill -TERM -f "user-data-dir=$d/p" ; sleep 4
  jq -s '.[0]*.[1]' $d/p/Default/Preferences prefs.json >$d/new && mv $d/new $d/p/Default/Preferences
  jq -s '.[0]*.[1]' "$d/p/Local State" local-state.json >$d/new && mv $d/new "$d/p/Local State"
fi
run brave://newtab/ & sleep 22; run brave://newtab/ & sleep 5; import -window root $d.newtab.png
run https://example.com/ & sleep 8; import -window root $d.page.png
pkill -TERM -f "user-data-dir=$d/p"; sleep 4
{ echo "== $c"; jq -c '{ntp:(.brave.new_tab_page//{}|with_entries(select(.key|test("p3a|count")|not))),tabs:.brave.tabs,wallet:.brave.wallet.show_wallet_icon_on_toolbar,leo:.brave.ai_chat.show_toolbar_button,theme:.extensions.theme.id}' $d/p/Default/Preferences
  jq -c .browser.enabled_labs_experiments "$d/p/Local State"
  jq -c '[.extensions.settings//{}|to_entries[]|select(.value.location|IN(6,7,8,9))|[.value.manifest.name,.value.location,.value.disable_reasons]]' $d/p/Default/Preferences $d/p/Default/Secure\ Preferences 2>/dev/null; } > $d.txt
kill $x
