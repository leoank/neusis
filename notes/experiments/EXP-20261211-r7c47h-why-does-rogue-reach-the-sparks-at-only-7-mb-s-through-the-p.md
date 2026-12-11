---
id: EXP-20261211-r7c47h
type: experiment
schema_version: 1
title: Why does rogue reach the sparks at only ~7 MB/s through the peer relay on ghost001 — a per-flow window over the long round trip, or a capacity limit somewhere on the path?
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
Through the peer relay on ghost001 (EXP-20261211-kdyfte), 64 MB from rogue to lgspark4 over
sandhi ran at about 7 MB/s, while rogue's own link managed 33-48 MB/s and the spark's more
(EXP-20261211-jrh3xy). Ank expects about 30. Where is the bottleneck?

The path is rogue's sandhi (tsnet, a userspace TCP stack) → WireGuard over UDP → the relay on
ghost001 (OCI, US, about 80 ms from rogue) → lgspark4's sandhi (tsnet) → its sshd. A single TCP
flow carries at most one window per round trip, and the relay puts two long hops in each: 7 MB/s
× ~0.16 s is about 1.1 MB, which looks like a fixed window. The candidates are tsnet's netstack
buffers, or ssh's channel window (OpenSSH's default is 2 MB).

rogue moved to a college network on 2026-12-11, so the baselines are measured again.

## Hypothesis and predictions
- **H1: a per-flow window over the round trip.**
  - The relay path's RTT is about twice the rogue→ghost001 RTT.
  - One flow to ghost001 directly, one hop, runs about twice as fast as one to lgspark4 through
    the relay.
  - Four parallel flows to lgspark4 add up to well over one flow (at least 2.5 times).

  If false, rates do not scale with 1/RTT, and parallel flows share one fixed total: a capacity
  limit (the relay's CPU, ghost001's network, a tsnet throughput cap).
- **H2: ssh is not the limiter.** A flow without ssh's channel window (a raw TCP stream to a
  port the spark's sandhi forwards) runs no faster than ssh. If false, ssh's window is the cap.

## Plan
From rogue:
1. Baselines on the new network: Cloudflare up and down (64 MB); ping through sandhi's TUN to
   `sandhi-ghost001.leoank.internal` and `sandhi-lgspark4.leoank.internal`.
2. One flow, 64 MB via ssh: to ghost001 (direct on leoank), to lgspark4 (through the relay).
3. Four parallel 32 MB flows via ssh to lgspark4, with the aggregate rate.
4. The relay's allocations during the runs, to confirm the path.
5. H2 is left for a follow-up if H1 does not explain the rate. A raw TCP test needs a listener
   on the spark that sandhi forwards, which is a config change.

## Success criteria
- H1: four flows ≥ 2.5 × one flow to lgspark4, and the one-flow rates roughly in inverse
  proportion to the RTTs (within a factor of 1.5).

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261211-r7c5j9]] compute run, not yet described

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
