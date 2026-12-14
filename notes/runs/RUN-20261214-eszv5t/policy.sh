#!/usr/bin/env bash
# EXP-20261214-ed8pcx: put leoank's policy into the measurement state and back, from rogue.
#   policy.sh on       save the live policy (policy.before.hujson, here, not committed), then
#                      add a derpMap with region 900 = ghost001's derper and
#                      OmitDefaultRegions, so every leoank node homes on it
#   policy.sh off      post the saved policy back, byte for byte
# The address comes from oci-anklab's output, the CertName from the derper's log on ghost001;
# neither is printed. Admin API with leoank's OAuth client (~/.config/tailscale-admin).
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd); repo=$(cd "$here/../../.." && pwd)
D=${TMPDIR:-/tmp}/eszv5t; mkdir -p "$D"; chmod 700 "$D"
api=https://api.tailscale.com/api/v2; c=~/.config/tailscale-admin
tok=$(curl -sS -d "client_id=$(command cat $c/leoankTsClientId)" -d "client_secret=$(command cat $c/leoankTsClientSecret)" $api/oauth/token | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["access_token"])')
get() { curl -sS -D "$D/hdr" -H "Authorization: Bearer $tok" -H 'Accept: application/hujson' $api/tailnet/-/acl -o "$1"; }
post() { # file
  etag=$(grep -i '^etag:' "$D/hdr" | cut -d' ' -f2- | tr -d '\r')
  curl -sS -o "$D/post.out" -w 'post http %{http_code}\n' -X POST $api/tailnet/-/acl -H "Authorization: Bearer $tok" \
    -H 'Content-Type: application/hujson' -H "If-Match: $etag" --data-binary @"$1"
  get "$D/live"; cmp -s "$D/live" "$1" && echo "live policy = $(basename "$1")"
}
case ${1:-} in
on)
  get "$here/policy.before.hujson"
  ip=$(cd "$repo" && nix run .#oci-anklab.terraform -- output -json 2>/dev/null | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["instances"]["value"]["ghost001"]["public_ip"])')
  cert=$(ssh -o BatchMode=yes root@ghost001 'journalctl -u leoank-derper -o cat | grep -o "sha256-raw:[0-9a-f]*" | tail -1')
  [ -n "$ip" ] && [ -n "$cert" ]
  python3 -I - "$here/policy.before.hujson" "$D/after.hujson" "$ip" "$cert" <<'PY'
import sys
src, dst, ip, cert = sys.argv[1:]
s = open(src).read()
assert '"derpMap"' not in s, "policy already has a derpMap"
i = s.rindex("}")
block = '''
\t// EXP-20261214-ed8pcx (temporary): every node homes on ghost001's derper
\t"derpMap": {
\t\t"OmitDefaultRegions": true,
\t\t"Regions": {
\t\t\t"900": {
\t\t\t\t"RegionID": 900,
\t\t\t\t"RegionCode": "ghost",
\t\t\t\t"RegionName": "ghost001 (OCI)",
\t\t\t\t"Nodes": [{
\t\t\t\t\t"Name": "900a",
\t\t\t\t\t"RegionID": 900,
\t\t\t\t\t"HostName": "derp-ghost001",
\t\t\t\t\t"IPv4": "%s",
\t\t\t\t\t"CertName": "%s",
\t\t\t\t\t"DERPPort": 443,
\t\t\t\t\t"STUNPort": 3478,
\t\t\t\t}],
\t\t\t},
\t\t},
\t},
''' % (ip, cert)
head = s[:i].rstrip()
if not head.endswith(",") and not head.endswith("{"): head += ","
open(dst, "w").write(head + "\n" + block + "}\n")
PY
  curl -sS -o "$D/validate.out" -w 'validate http %{http_code}\n' -X POST $api/tailnet/-/acl/validate -H "Authorization: Bearer $tok" -H 'Content-Type: application/hujson' --data-binary @"$D/after.hujson"
  head -c 300 "$D/validate.out" | sed -E 's/([0-9]{1,3}\.){3}[0-9]{1,3}/<addr>/g'; echo
  post "$D/after.hujson" ;;
off)
  get "$D/cur"; post "$here/policy.before.hujson" ;;
*) echo "usage: $0 on|off" >&2; exit 2 ;;
esac
