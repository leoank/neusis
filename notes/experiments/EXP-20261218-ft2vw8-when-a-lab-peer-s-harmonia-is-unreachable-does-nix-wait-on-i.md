---
id: EXP-20261218-ft2vw8
type: experiment
schema_version: 1
title: When a lab peer's harmonia is unreachable, does Nix wait on it once per nix command or once per path, and does each new command pay the wait again?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261218-e7thr5]
created: 2026-12-18
author: agent:claude
protocols: []
materials: []
tags: [harmonia, cache, lab, substituters]
review: approved
approval: {by: ank, on: 2026-12-23}
found: When a lab peer's harmonia is unreachable, does Nix wait on it once per nix command or once per path, and does each new command pay the wait again?
---

## Question
In [[RUN-20261218-e7ycvf]] a build of one new path took 35 s with oppy unreachable and 93 s with
oppy and spirit unreachable. Ank asked whether Nix asks the unreachable machine again for every
path: a build with hundreds of new paths would then take hours. Lab machines run Nix 2.34.9.

## Hypothesis and predictions
- H1: Nix waits on an unreachable substituter once per nix command, not once per path. Nix's
  HTTP binary cache store disables itself for 60 s after a failed request when `fallback` is
  set. Prediction: a build of 20 new independent paths with oppy unreachable takes about as
  long as one path (~35 s), and oppy sees connection attempts from one or a few source ports,
  not 20+. If false: ~20 x 30 s.
- H2: each new nix command pays the wait again, since the disabled state lives in the daemon's
  per-connection worker. Prediction: a second command right after the first takes ~35 s again.
- H3: fetching a 20-path closure from spirit's harmonia with oppy unreachable waits once, not
  per path.

## Plan
1. RUN: the lab's `cache.nix` in three VMs (as [[RUN-20261218-e7ycvf]]), oppy's port 5000
   dropped with an nft rule that logs each SYN; on karkinos, time a 20-path build twice and a
   20-path substitution from spirit; count the distinct source ports oppy saw for each.

## Success criteria
The times and port counts decide H1 to H3 directly; one run with all three.

## Runs

## Conclusion
Draft, for ank to approve. H1, H2 and H3 held: an unreachable peer costs about 30 s once per
nix command that asks the caches for anything (builds of new paths, substitution), not once
per path, because Nix disables a failing HTTP cache for 60 s within that command (needs
`fallback`, which the lab sets). Every new command pays it again. Commands whose paths are all
already in the local store ask no cache and pay nothing.
