---
id: EXP-20261211-jrh3xy
type: experiment
schema_version: 1
title: Is the 2.4 MB/s between rogue off-site and the sparks set by the DERP relay both routes go through, or by rogue's eduroam uplink — would a relay of Ank's own raise it?
project: PRJ-0001
status: planned           # planned | active | paused | concluded | abandoned
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-11
author: agent:claude
protocols: []
materials: []
tags: []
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
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261211-jrh474]] compute run, not yet described

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
