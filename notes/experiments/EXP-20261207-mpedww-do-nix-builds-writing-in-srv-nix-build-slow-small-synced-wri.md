---
id: EXP-20261207-mpedww
type: experiment
schema_version: 1
title: Do nix builds writing in /srv/nix-build slow small synced writes on ghost001's /srv volume, where the saarthi hub's SQLite lives, and does the same load on the root disk leave /srv alone?
project: PRJ-0001
status: concluded          # planned | active | paused | concluded | abandoned
outcome: positive           # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-07
author: agent:claude
protocols: []
materials: []
tags: [ghost001, saarthi, storage, nix]
review: approved
approval: {by: ank, on: 2026-12-07}
---

## Question
On 2026-12-07 the saarthi hub on ghost001 logged 14 `slow statement` warnings (SQLite
statements over 1 s, up to 7 s), against 0-2 a day for the two weeks before; 12 of them fell
inside comin's two builds on ghost001 that day. ghost001 builds in `/srv/nix-build`
(`nix.settings.build-dir`, commit 158a0eb, when the root disk was 50 GB), on the same 100 GB
Balanced block volume (10 VPU/GB, about 48 MB/s) as the hub's `hub.db` and VictoriaMetrics.
Does build I/O on `/srv` slow the small synced writes SQLite makes there, and would moving
the builds to the root disk (now 100 GB, half free) spare `/srv`, given that both volumes
are network-attached to the same instance?

## Hypothesis and predictions
H1: large buffered writes on `/srv` queue the small synced writes behind them.
- If H1 holds: synced 4 KiB writes on `/srv` take ms at rest (case A) and hundreds of ms to
  seconds under a build-like write load on `/srv` (case B); the same load on the root disk
  (case C) leaves them near case A.
- If false: B looks like A (the hub's slow statements have another cause), or C looks like B
  (the instance's shared network path to its volumes is the bottleneck, and moving the
  build directory would not help).

## Plan
1. RUN script, from the neusis root on a Mac with ssh to ghost001 as ank (no root needed):
   - probe: a nix build on ghost001 (preferLocalBuild, so it is not offloaded) that writes
     4 KiB with `dd oflag=dsync` in its build directory (`/srv/nix-build`) every 0.2 s for
     90 s and records each write's latency;
   - load on `/srv`: a concurrent nix build writing zeros with `dd bs=1M` in its build
     directory for 80 s (buffered, as a build's unpack and compile writes are);
   - load on root: the same `dd` as ank into `~` on ghost001.
2. Cases, one after another: A probe alone, B probe + load on `/srv`, C probe + load on root.
3. Per case: probe latency p50/p95/p99/max and writes over 100 ms and 1 s; the load's MB/s;
   `/proc/diskstats` deltas for sda (root) and sdc (`/srv`); the hub's slow statements.
4. Then move `build-dir` back to the root disk (the decision this rests on), and after
   comin deploys it, check that a build no longer writes to sdc.

## Success criteria
A and B differ clearly (B's p99 or max at least 10x A's, or B producing writes over 1 s)
and C stays within 2x of A: the build directory moves to the root disk. If C is as bad as
B, the move is pointless and the volume tier (VPUs) is what to look at instead.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.

- [[RUN-20261207-mpmvrz]] probe on /srv at rest, with a build writing 4 GiB in /srv/nix-build, and with the same write on the root disk: synced writes 4 ms at rest, 3.4 s median and 8.8 s max under the /srv build (21 hub slow statements), 4 ms with the load on root
- [[RUN-20261207-mpmvrz]] compute run, not yet described

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.

*Draft by agent:claude, for review.* H1 holds. A build writing on `/srv` stalls the small synced
writes the saarthi hub's SQLite makes there by seconds (median 3.4 s, up to 8.8 s, against 4 ms
at rest), because each Balanced volume drains a burst at ~50 MB/s and queues everything behind
it; this is what the hub's slow statements on 2026-12-07 were. The same load on the root disk
leaves `/srv` at 4 ms, so the two volumes do not share a bottleneck. Decision: ghost001 builds on
the root disk again (the 50 GB root that put them on `/srv` is now 100 GB). The stall moves with
them to the root disk's own synced writers (the nix database, journald), which wait during a
large build; if that bites, the next lever is the volumes' performance tier, not their layout.
