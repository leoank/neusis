---
id: EXP-20261214-ed8pcx
type: experiment
schema_version: 1
title: Does an own derper on ghost001 beat DERP London for oppy to lgspark4?
found: no, one flow still runs at 0.5 MB/s, so TCP inside the DERP connection caps it, not London's limit; four flows reach 1.5 MB/s against London's 0.6
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: negative         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261211-r7c47h, EXP-20261211-kdyfte]
created: 2026-12-14
author: agent:claude
protocols: []
materials: []
tags: [network, tailscale, derp, oppy, sparks]
---
## Question
oppy's network blocks UDP, so on leoank it reaches lgspark4 only through Tailscale's DERP in
London, at 0.4-0.6 MB/s with both ends idle and no gain from parallel flows
(RUN-20261211-rc86z7): the shared region's per-client limit. Would a derper of our own,
reached over TCP 443 like any DERP, carry more? The only host with a public address is ghost001
(OCI, US East), so the path gets longer: oppy → ghost001 → lgspark4 instead of a hop to London.

## Hypothesis and predictions
- **H1: the shared region's limit is the cap, not the path.** Through ghost001's derper, one
  64 MB flow from oppy to lgspark4 runs at least 4× the London rate (≥ 2 MB/s), and four
  parallel flows add up to more than one. The round trip roughly doubles (about 84 → 150-200 ms).
  If false, the rate stays near 0.5 MB/s: TCP-over-TCP through any relay on this path, or
  oppy's network, limits it.
- **H2: the derper admits only leoank's nodes**: `-verify-clients` against the relay's
  tailscaled lets oppy and lgspark4 connect (their sandhi reports the region as home), and the
  derper's log has no rejections for them.

## Plan
1. Set up: `features/nixos/leoank-derper.nix` on ghost001 (derper on TCP 443, STUN on UDP 3478,
   self-signed certificate for `derp-ghost001`), the OCI security list's new TCP 443 and UDP
   3478 rules (`oci-anklab` apply), and the derper's CertName from its log.
2. Check from oppy that TCP 443 to ghost001 answers (`/derp/probe`).
3. leoank's policy, through the admin API (ETag, If-Match): a `derpMap` with region 900
   `ghost001` (HostName `derp-ghost001`, its address in IPv4, the pinned CertName) and, for the
   measurement only, `OmitDefaultRegions: true`, so every leoank node homes on it.
4. The RUN-20261211-rc86z7 measurement from oppy to lgspark4: path (`sandhi peer`), one 64 MB
   flow twice, four 32 MB flows twice, CPU on both ends.
5. Restore the policy exactly as it was (the saved copy, byte for byte), and check the nodes
   go back to London.

## Success criteria
- H1: one flow ≥ 2 MB/s through region 900.
- H2: oppy's and lgspark4's paths show region 900; no unverified-client rejections for them.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261214-eszv5t]] with every leoank node homed on ghost001's derper, oppy → lgspark4:
  - one flow ran at 0.5 MB/s, as through London;
  - four flows added up to 1.4-1.5 MB/s, about 3× London;
  - both ends idle; path `derp ghost`, 96 ms; no rejected clients.

## Conclusion
*Draft for review.*
- **H1 is false for one flow.** Our own derper, with no rate limit, carries one flow at the
  same 0.5 MB/s as London. So the cap per flow isn't the shared region's per-client limit;
  it's in the DERP path itself.
- Parallel flows do add up through our derper (1.5 MB/s for four), where London held them to
  0.5-0.6 in total. So London's per-client limit is real, but it's the second cap.
- 0.5 MB/s at 96 ms is about 48 KB in flight per flow. Through the UDP peer relay, rogue's
  flows carried about 1.1 MB per round trip (EXP-20261211-r7c47h), so sandhi's own window
  isn't the limit. TCP inside the DERP TCP connection is.
- A likely cause, not tested: derper's small per-client send queue drops packets under
  bursts, and the inner TCP backs off.
- **H2 holds:** with `-verify-clients` against the leoank relay's tailscaled, oppy and
  lgspark4 connected with no rejections.
- **Decision for Ank:** keep the derper or drop it. As it stands, it helps a node without UDP
  only when several flows run in parallel, and only if leoank's policy makes nodes use it.
  Nodes home by latency, and ghost001 is farther from oppy and the sparks than London.
- The real fix for oppy is UDP out of its network, or a host it can reach over UDP. A peer
  relay needs UDP from oppy as well.
