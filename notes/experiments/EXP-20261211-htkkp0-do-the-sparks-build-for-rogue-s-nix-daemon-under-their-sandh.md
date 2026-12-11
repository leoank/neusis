---
id: EXP-20261211-htkkp0
type: experiment
schema_version: 1
title: Do the sparks build for rogue's nix-daemon under their sandhi names (sandhi-lgspark<N>.leoank.internal through sandhi's TUN), and how does sandhi's path compare with the lab network for moving build inputs?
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
EXP-20261209-ge7s2z showed that a spark builds for rogue's nix-daemon. It reached lgspark4 at
its lab address as `ssh-ng://kumar@<spark>`, with the fleet key forced to the spark's nix
daemon in proot. A permanent builder entry waited on a name root could resolve without lab
names in neusis. sandhi now runs on the sparks as `sandhi-lgspark<N>` on leoank, publishing
their sshd. rogue resolves `<peer>.leoank.internal` system-wide (`/etc/resolver`), and its
sandhi TUN carries the flows.

Ank's plan: the sparks become the aarch64-linux builders in the registry, and curiosity leaves
it. Before that, check that:
- the route works for root's ssh through sandhi;
- sandhi's path is fast enough. rogue still copies inputs the spark cannot substitute, and the
  outputs come back the same way.

## Hypothesis and predictions
- **H1: a build over the sandhi name.** With only
  `ssh-ng://kumar@sandhi-lgspark4.leoank.internal` as builder (fleet key, the spark's host key
  pinned), a trivial aarch64-linux build and GNU hello from source complete on lgspark4. Their
  times are close to ge7s2z's (5 s and 43 s). If false: name resolution or the TUN fails for
  root, or the forced command misbehaves through sandhi.
- **H2: throughput.** Piping 256 MB through ssh to lgspark4 runs at a useful fraction of the
  lab route: at least 20 MB/s, or a third of the lab route's rate. If false, large inputs are
  better left to the spark's own substituters, and the builder entry should say so.

## Plan
From rogue, as ank (rogue's daemon does the builder ssh as root):
1. H1: ge7s2z's `nix build --builders` runs with the sandhi name, a trivial build unique to
   the run and hello rebuilt from source, both timed, then both outputs checked in rogue's
   store.
2. H2: `head -c 256M /dev/zero | ssh kumar@<route> 'cat >/dev/null'`, timed, three times each
   over the sandhi name (TUN) and the lab route (ank's ssh config); plus ping times.
3. Nothing to clean up: the outputs are throwaway store paths.

## Success criteria
- H1: both builds exit 0 with the spark as builder, and the outputs are valid on rogue.
- H2: the sandhi route's median is at least 20 MB/s or a third of the lab route's.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261211-htq10g]] compute run, not yet described

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
