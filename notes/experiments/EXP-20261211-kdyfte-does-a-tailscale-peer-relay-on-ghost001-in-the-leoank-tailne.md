---
id: EXP-20261211-kdyfte
type: experiment
schema_version: 1
title: Does a Tailscale peer relay on ghost001, in the leoank tailnet, carry rogue's sandhi traffic to the sparks faster than Tailscale's shared DERP?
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
EXP-20261211-jrh3xy found that rogue, off-site, reaches the sparks over sandhi (leoank) at
about 2.6 MB/s. The path is relayed by Tailscale's shared London DERP, about 15 times below
either side's own link. rogue and the sparks never go direct to each other, but each goes
direct to ghost001, which has a public address. sandhi embeds tailscale.com v1.104.1, which
can use a peer relay as a client.

Proposed (Ank, 2026-12-11): a peer relay on ghost001 in the leoank tailnet.
- **The relay node:** a second, relay-only `tailscaled` on ghost001 (userspace networking,
  in-memory state, joined with anklab's leoank key as `relay-ghost001`), with
  `tailscale set --relay-server-port=40000`. ghost001's own `tailscaled` stays on runxi.
- **Open UDP 40000** in ghost001's NixOS firewall and OCI security list.
- **A grant in leoank's policy:** `tailscale.com/cap/relay` from `tag:neusis` to `tag:neusis`.

Does rogue's sandhi traffic to lgspark4 then take the relay instead of DERP, and is it faster?
ghost001 is about 80 ms from rogue, so each relayed packet makes two long hops.

## Hypothesis and predictions
- **H1: the relay is used.** With the relay up and granted, rogue's and lgspark4's tsnet logs
  show their path to each other moving off DERP onto the relay at ghost001:40000. If false,
  the clients keep DERP: the grant, the port or the clients' support is missing.
- **H2: it is faster.** 64 MB from rogue to lgspark4 over sandhi runs above 5 MB/s (at least
  twice DERP's 2.6 MB/s). If false, the long hops through the US cost more than the shared
  relay's limit, and a relay belongs nearer London.

## Plan
1. Before: 64 MB over sandhi to lgspark4, three times, as in jrh3xy.
2. Set up the relay: the grant (via leoank's admin API), the OCI rule (terranix apply), the
   NixOS relay service and firewall port deployed to ghost001.
3. After: `tailscale --socket <relay> status` on ghost001; tsnet logs on both ends for the
   path to each other; the same 64 MB transfers three times.
4. If it is no faster, remove the relay, the port and the grant again.

## Success criteria
- H1: a log line on rogue or lgspark4 naming the relay for the other.
- H2: the median after is above 5 MB/s.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261211-kdyg02]] compute run, not yet described

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
