---
id: ANA-20261214-jx094z
type: analysis
schema_version: 1
title: "Network paths to the LMB sparks: what sets the rate on each path (DERP, peer relay, direct, own derper, the fabric), and what is open"
project: PRJ-0001
experiments: [EXP-20261211-jrh3xy, EXP-20261211-kdyfte, EXP-20261211-r7c47h, EXP-20261214-ed8pcx, EXP-20261214-ed8n6r, EXP-20261209-ge7s2z]
artifacts: []
code: ""                  # path to the notebook or script
status: active            # planned | active | done | abandoned
created: 2026-12-14
author: agent:claude
tags: [network, tailscale, sandhi, derp, sparks, rdma]
review: pending
---
## Question
How fast can the fleet's machines move data to and from the LMB sparks, over sandhi (leoank)
and over the sparks' own fabric? What sets the rate on each path, and what's worth trying
next? This page draws together the experiments of 2026-12-09..14, so the work can be picked up
later. Each experiment's conclusion is still a draft for Ank's review.

## Method
Each path was measured with a script and recorded as a run under its experiment:
- **over sandhi:** timed ssh streams of zeros (one flow, and four in parallel), sandhi's own
  `ping`/`peer` for the path, and `top` on both ends;
- **over the fabric:** perftest (`ib_write_bw` and friends) on the sparks, unprivileged.

Addresses are kept out of the pages.

## Result

**What sets the rate, path by path (single flow unless noted):**

| from → to | path | rate | what sets it | experiment |
|---|---|---|---|---|
| rogue (eduroam) → lgspark4 | Tailscale DERP London | ~2.5 MB/s | the shared region's per-client limit | EXP-20261211-jrh3xy |
| rogue (eduroam) → lgspark4 | peer relay on ghost001 (US) | ~7 MB/s | the ~160 ms round trip through the US, or the relay hop | EXP-20261211-kdyfte |
| rogue (college) → lgspark4 | direct | 14-19 MB/s; 23-30 for four flows | CPU in the spark's sandhi (94% of a core, +29% proot) per flow; rogue's upload in total | EXP-20261211-r7c47h |
| oppy (no UDP) → lgspark4 | DERP London | 0.4-0.6 MB/s, any parallelism | a DERP-over-TCP cap per flow, and London's per-client limit on the total | EXP-20261211-r7c47h (RUN-20261211-rc86z7) |
| oppy (no UDP) → lgspark4 | own derper on ghost001 | 0.5 MB/s; 1.5 for four flows | the DERP-over-TCP cap per flow, still; no total limit | EXP-20261214-ed8pcx |
| lgspark3 → lgspark4 | direct RoCE cable, RDMA | 109 Gb/s per function | PCIe Gen5 x4 | EXP-20261214-ed8n6r |
| lgspark4 → lgspark3 | same cable | 13.5 Gb/s | unknown, invisible without root: no errors, drops or pause | EXP-20261214-ed8n6r |

**What we know:**
- **Direct UDP is the fast path,** but whether it forms depends on the networks. From eduroam,
  rogue and the sparks never went direct to each other: a firewall on one side drops
  unsolicited inbound UDP. Which one is untested. From the college network they did.
- **Once direct, the cap is CPU in sandhi's userspace path** (tsnet's netstack plus WireGuard),
  per flow. On the sparks proot's ptrace adds to it. Parallel flows reach the link.
- **The peer relay on ghost001 is kept** (`features/nixos/leoank-peer-relay.nix`, UDP 40000,
  the policy grant). It helps any node with UDP that can't go direct. Its cost is distance:
  ghost001 is in the US and the sparks are in the UK.
- **Without UDP (oppy's network), every path is DERP over TCP,** and one flow inside it gets
  about 48 KB per round trip, our own server included. So an own derper only lifts the total
  over parallel flows. The likely cause is derper's small per-client queue dropping bursts
  under the inner TCP; that's untested.
- **The own derper** (`features/nixos/leoank-derper.nix`, committed in c4cadcf) runs on
  ghost001 but is unused: leoank's policy has no derpMap. Keeping or dropping it is Ank's
  decision. The recommendation is to drop it, unless the queue explanation can be tested and
  tuned.
- **The sparks' fabric** is lgspark2 — lgspark4 (port 1) and lgspark4 (port 0) — lgspark3.
  RDMA works as kumar with RoCE v1 GIDs (`-x 0`); the ports have no IP addresses.
- **The sparks as rogue's builders** (EXP-20261209-ge7s2z, ADR-0032) carry real builds. During
  ghost001's 336-derivation build on 2026-12-14, their `launcher daemon` dropped the
  connection twice ("Nix daemon disconnected unexpectedly"); a retry got through.

**Open, in the order worth picking up:**
1. **oppy without DERP:** `ssh -J ghost001` to a spark. oppy → ghost001 is plain TCP, which
   oppy's network allows, and ghost001 → spark goes over sandhi. If ghost001 reaches the
   sparks direct over UDP, this skips DERP altogether. Untested; the prediction is several
   MB/s per flow, bounded by the ~80 ms hops through the US.
2. **The spark's sandhi outside proot** (a static build), to lift the per-flow CPU cap from
   14-19 MB/s. A sandhi-side profile of the netstack would come next.
3. **A relay nearer the UK** (a peer relay, or a derper for UDP-less nodes, on a small VM in
   London) to replace ghost001's two US hops. That would mean paying for a VM, or a free-tier
   region in the UK.
4. **The builders' disconnects:** reproduce with a parallel build against one spark and read
   its `launcher daemon` side. The suspects are proot and the daemon's stdio under load.
5. **For Scientific Computing** (the report was sent to Ank on 2026-12-14):
   - the 13.5 Gb/s direction from lgspark4 to lgspark3;
   - lgspark2's management link and home;
   - addresses on the fabric ports.
   After that, measure lgspark4 → lgspark2, which would tell whether lgspark4's transmit or
   lgspark3's receive is the limit, and both functions at once.
6. **Decide the derper:** drop it (revert c4cadcf's feature and wiring, close TCP 443 and UDP
   3478 in OCI), or test the queue explanation first.
