---
id: EXP-20261211-jrh3xy
type: experiment
schema_version: 1
title: Is the 2.4 MB/s between rogue off-site and the sparks set by the DERP relay both routes go through, or by rogue's eduroam uplink — would a relay of Ank's own raise it?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: approved
approval: {by: ank, on: 2026-12-23}
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-11
author: agent:claude
protocols: []
materials: []
tags: []
found: Is the 2.4 MB/s between rogue off-site and the sparks set by the DERP relay both routes go through, or by rogue's eduroam uplink — would a relay of Ank's own raise it?
---

## Question
EXP-20261211-htkkp0 measured 2.5 MB/s from rogue (off-site, on the University's eduroam) to
lgspark4 over sandhi, and 2.3 MB/s over the lab route. Both routes appear to be relayed
through Tailscale's London DERP:
- `tailscale ping bbaum-pc-5` (the lab route's subnet router) says "via DERP(lhr)".
- rogue's and lgspark4's tsnet logs never record a direct path to each other, though each
  reports working UDP and endpoint-independent NAT mapping.

Ank asks whether a DERP relay of his own would raise the rate, or whether eduroam's uplink is
the limit. A relay helps only if each side's own link is well above 2.5 MB/s. It then helps
by replacing Tailscale's shared relay; a direct path would remove the relay altogether.

## Hypothesis and predictions
- **H1: the relay is the limit.** rogue's upload, measured directly to a nearby endpoint, is
  well above 2.5 MB/s (above 10 MB/s), and so is lgspark4's download. If false, rogue's
  uplink is near 2.5 MB/s, and no relay helps.
- **H2: the routes are relayed.** `tailscale ping` to bbaum-pc-5 reports DERP. For sandhi, the
  tsnet logs on both ends show no direct path between rogue and lgspark4 during the transfer.

## Plan
1. `tailscale ping -c 5 bbaum-pc-5` on rogue.
2. rogue: 64 MB uploaded to `speed.cloudflare.com/__up` (zeros) and 64 MB downloaded from
   `__down`, timed, three times each.
3. lgspark4, outside proot: the same three downloads and uploads.
4. 64 MB over sandhi to lgspark4 (as htkkp0's followup), with both tsnet logs grepped for
   "now using" lines afterwards.

## Success criteria
- H1: rogue's median upload and lgspark4's median download both exceed 10 MB/s.
- H2: DERP for the lab route; no direct path between rogue and lgspark4 in the logs.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv.
  relayed path 2.6 MB/s; the lab route via DERP(lhr); rogue and lgspark4 never direct.

## Conclusion
*Draft by agent:claude, 2026-12-11, for Ank's review.*

**Positive on both: the relay sets the rate, not eduroam.**
- rogue uploads at 33-48 MB/s and lgspark4 downloads at 155-236 MB/s on their own links. The
  path between them runs at 2.6 MB/s, about 15 times below the slower of the two (H1).
- Both routes are relayed through Tailscale's London DERP. The lab route (bbaum-pc-5's subnet
  routes) says so outright; sandhi's tsnet never recorded a direct path between rogue and
  lgspark4 (H2).
- Tailscale's shared DERP servers limit each client's bandwidth, which fits a flat ~2.5 MB/s on
  both routes.

**What would raise it:**
- **A direct path** removes the relay altogether. Each end has working UDP and
  endpoint-independent mapping, and each goes direct to ghost001, which has a public address.
  They don't go direct to each other, so a firewall on at least one side (the University's or
  LMB's) drops unsolicited inbound UDP, which hole punching needs. Not tested which.
- **A relay of Ank's own** (a derper with a public address and TLS on 443, or Tailscale's
  newer peer relay on a tailnet node with an open UDP port) replaces the shared relay. Its rate
  is bounded by its own link and its distance: ghost001 is 80 ms away (US), so a relay there
  pays two long hops. One in or near London or Cambridge would be the useful place.

**Not tested:** a relay of Ank's own, which firewall blocks the direct path, and whether
sandhi's tsnet supports peer relays.
