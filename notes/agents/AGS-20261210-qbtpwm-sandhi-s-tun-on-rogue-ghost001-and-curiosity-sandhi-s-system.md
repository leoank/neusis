---
id: AGS-20261210-qbtpwm
type: agent_session
schema_version: 1
title: "sandhi's TUN on rogue, ghost001 and curiosity: sandhi's system modules imported, resolved on curiosity (sandhi phase 2, item 2.9)"
model: ""
harness: claude-code
session_id: 7331c2dd-e734-4411-a648-31837e8a8ebf
host: rogue
started: 2026-12-10T21:16+00:00
finished: null
created_entities: []
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-10
author: agent:claude
---

## Task
From sandhi's session (sandhi AGS-20261209-t0zw4y): the owner chose to keep sandhi's system
modules in the sandhi repo (sandhi ADR-0010) and to turn on systemd-resolved on curiosity.
Here: import them on rogue, ghost001 and curiosity, with leoank's domain in one place for
the daemon and the system, and the daemon told to use the TUN.

## What happened
The sandhi input to `38fa5c7`. `users/ank/services/sandhi.nix` now holds the domain list for
both sides and defines `features.{nixos,darwin}.sandhi` (`networking.sandhi` for ank); a new
host option `ank.host.sandhiTun` sets the daemon's `tun` (the device on Linux, the helper's
socket on darwin), on for rogue, ghost001 and curiosity only, as the lab servers and sparks
have no root for it. The three machines import `inputs.sandhi.{nixos,darwin}Modules.sandhi`
and the feature; curiosity gets `services.resolved.enable`. Tests: `test-sandhi-tun` on the
three machines, `sandhi` in the exported darwin features. T0 435/435 on both systems;
rogue, ghost001, curiosity and five homes evaluate; the systems of rogue, ghost001 and curiosity build. The full T1
stopped at `ank@karkinos`'s rekeyed saarthi token, not in this store (not this change).

Then curiosity's comin deploy failed: networkd, on there for sandhi0 alone, failed its
wait-online after 120 s. Fixed in sandhi (`e3701aa`, wait-online off where NetworkManager
runs the links) with two small fixes; the input to `4a2b43f` (`e60bdad`), pushed to main and
every testing branch. Then sandhi on the sparks, after sandhi EXP-20261210-re6vgt showed it
runs in a spark's proot home: the `sandhi` bundles on the three sparks, state and socket on
/ssd, a dinit service, no ssh include there (the shared ~/.ssh); the leoank key rekeyed per
spark by copying each spark's rekeyed `saarthiNodeTailnetKey` (same source and recipient, so
the same rekeyed name), nothing decrypted. T0 436/436 on both systems.

Then mosh through sandhi (sandhi phase 3): the input to `c08bc30` (UDP through the TUN, UDP
forwards); every machine forwards UDP 60001-60010 and has mosh outside proot; where the TUN
is, `mosh` is `mosh -p 60001:60010 --experimental-remote-ip=local`. T0 436/436 on both.

Then ping through sandhi (sandhi phase 3's last item, its ADR-0011): the input to `4e8f6b6`,
whose TUN answers an ICMP echo to a peer's address after a real ping of the peer through
the tailnet; nothing else changes here. T0 436/436 on both.

Then sandhi's own names (sandhi phase 4's 4.2, its ADR-0012): the input to `d1d6e46`, which
answers `<peer>.leoank.internal` with the address of the peer's tailnet name; the system
modules route `leoank.internal` to sandhi's DNS beside `tail73031.ts.net` on rogue,
ghost001 and curiosity (not the backend's domains, as sandhi owns the zone itself). T0
436/436 on both; sandhi built for x86_64-linux.

Then sandhi's CLI (sandhi phase 6, its ADR-0013): the input to `cbaec6c`, with `sandhi
status`, `backends`, `peers`, `peer`, `ping` and `frontends`; nothing else changes here. T0
436/436 on both; sandhi built for x86_64-linux. Made in a clone of origin/main, as another
session had unpushed commits and uncommitted work in the checkout.

## What happened
