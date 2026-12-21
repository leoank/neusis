---
id: EXP-20261214-ed8n6r
type: experiment
schema_version: 1
title: Is the sparks direct fabric cabled 2-4-3, and what does RDMA get over it?
found: cabled lgspark2–4–3; unprivileged RoCE v1 runs at 109 Gb/s from 3 to 4 but only 13.5 Gb/s from 4 to 3, and lgspark2 can't be logged into
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-14
author: agent:claude
protocols: []
materials: []
tags: [lmb, sparks, rdma, network]
---
## Question
Each DGX Spark has a ConnectX-7 with two QSFP ports, each exposed as two RoCE functions
(`rocep1s0f{0,1}`, `roceP2p1s0f{0,1}`), all `ACTIVE` at 200 Gb/s. Ank says lgspark2, 3 and 4
are joined by a direct fabric and that lgspark2 should be reachable from lgspark4. Which port
goes to which spark, does RDMA work across it without root, and what does it carry?

Seen before the run (2026-12-14, from lgspark4): on its port 1 (`enp1s0f1np1`), IPv6
all-nodes ping is answered by one other machine, whose ssh host key is the one rogue recorded
for lgspark2 in November; lgspark2's management address gives "No route to host". Port 0 is
up with no IPv6 address (NetworkManager leaves it disconnected), and so are all four of
lgspark3's. Every RoCE function still has a link-local GID derived from its MAC, which is
enough for perftest with its connection setup over the management network.

## Hypothesis and predictions
- **H1: the cabling is lgspark2 — port 1 — lgspark4 — port 0 — lgspark3**, each a direct
  cable. Then an RDMA write from lgspark4's port 0 functions to lgspark3 completes on exactly
  one of lgspark3's ports (and the matching function), and every other pair fails with a
  retry/timeout error.
- **H2: the bandwidth is set by PCIe, not the 200 Gb/s port**: one function carries roughly
  half the port (about 90-100 Gb/s, x4 PCIe Gen5), and both functions of the same port
  together close to 200 Gb/s. If false, one function alone reaches about 190 Gb/s.
- **H3: lgspark2 is reachable but not usable as kumar**: L2/IPv6 reachability over port 1
  works, ssh refuses kumar's key (no shared home there). RDMA to it cannot be tested until it
  can be logged into.

## Plan
From rogue through lgspark4 (`run.sh`), unprivileged, a few seconds per test:
1. On lgspark4 and lgspark3: device, netdev, MAC, state, rate, GIDs.
2. Map lgspark4 port 0 to lgspark3: for every pair (lgspark4 f0 functions × lgspark3's four),
   `ib_write_bw -x 1` server on lgspark3, client on lgspark4, short; record success or error.
3. On the pair(s) that connect: bandwidth for one function (64 KiB messages, 5 s), both
   functions of the port at once, and latency (`ib_write_lat`).
4. lgspark2: IPv6 neighbours on port 1, ssh host key on the link-local address, and an ssh
   attempt as kumar.

## Success criteria
- H1: exactly one lgspark3 port pairs with lgspark4's port 0; lgspark2's host key on port 1.
- H2: one function ≤ 120 Gb/s and two functions together ≥ 1.6 × one.
- H3: ssh as kumar refused, IPv6 reachable.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261214-edhar1]] maps the cabling as predicted: lgspark2 on lgspark4's port 1,
  lgspark3 on its port 0. RDMA works without root (RoCE v1 GIDs) at 1.45 µs.
  - lgspark3 → lgspark4 runs at 109 Gb/s per function, PCIe x4-bound.
  - lgspark4 → lgspark3 is capped at 13.5 Gb/s, with no errors, drops or pause frames.
  - lgspark2 can't be tested: NetworkManager dropped the port's addresses, and kumar can't
    log in there.

## Conclusion
*Draft for review.*
- **H1 holds:** the fabric is lgspark2 — (port 1) — lgspark4 — (port 0) — lgspark3, direct
  cables. Port 0 on each side carries both of its functions.
- **RDMA works unprivileged** with GID index 0 (RoCE v1). RoCE v2 needs IP addresses on the
  ports, which nobody has configured (NetworkManager leaves them disconnected).
- **H2 holds in one direction only:**
  - lgspark3 → lgspark4 reaches 109 Gb/s per function, the PCIe Gen5 x4 limit. Both
    functions at once in that direction weren't measured.
  - lgspark4 → lgspark3 is capped at 13.5 Gb/s whatever the operation, QPs or message size,
    and not by packet loss.
  - So lgspark4's transmit or lgspark3's receive is limited, by firmware, QoS or a
    misconfiguration that only root can see.
- **H3 holds:** lgspark2 sits on the fabric but is unusable as kumar. Its management link is
  down ("No route to host"), ssh over the fabric refuses kumar's key, and lgspark4's port 1
  has since lost its addresses.

**For Scientific Computing:**
- the 13.5 Gb/s direction;
- lgspark2's management link and its home;
- IP addresses on the fabric ports, if RoCE v2, NCCL over TCP or a plain ssh path between the
  sparks is wanted.
