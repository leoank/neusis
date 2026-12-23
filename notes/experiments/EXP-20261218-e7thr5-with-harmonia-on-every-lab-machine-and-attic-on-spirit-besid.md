---
id: EXP-20261218-e7thr5
type: experiment
schema_version: 1
title: With harmonia on every lab machine and attic on spirit beside it, does a build on one lab machine reach the others with no push, does a token push to attic reach them, and do builds survive a peer or the cache being down?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261217-06e0c1]
created: 2026-12-18
author: agent:claude
protocols: []
materials: []
tags: [harmonia, attic, cache, lab]
review: approved
approval: {by: ank, on: 2026-12-23}
found: With harmonia on every lab machine and attic on spirit beside it, does a build on one lab machine reach the others with no push, does a token push to attic reach them, and do builds survive a peer or the cache being down?
---

## Question
[[EXP-20261217-06e0c1]] made the lab share builds by pushing every path to attic on spirit
(watch-store on each machine, a machine token). Ank split the roles: the lab's machines share
builds with each other through harmonia, which serves each machine's own store, and attic stays
on spirit for ank's own machines and CI, which push with their tokens. Both go in the lab PR.
Does that work on the lab's nixpkgs (a32edd7): harmonia on all three, each using the other two
and attic as substituters, with separate signing keys for harmonia and attic?

## Hypothesis and predictions
- H1: the three machines evaluate with the change (harmonia socket on 5000, the two peers and
  attic as substituters, both public keys trusted, no watch-store), and the units build.
- H2: a build by an unprivileged user on oppy is fetched by karkinos and spirit from oppy's
  harmonia with no push step, signed with the harmonia key. If false: not found, or rejected
  as unsigned.
- H3: a path pushed to attic with a user token from one machine is fetched by another from
  attic, signed with attic's key; attic does not need harmonia's key to serve it.
- H4: with oppy's harmonia refused, then unreachable, and with atticd stopped, builds on
  karkinos still succeed (fallback, connect-timeout 5).
- H5: harmonia and atticd run side by side on spirit (ports 5000 and 8080).

## Plan
1. Change the lab clone (branch ank/attic-cache): `machines/common/cache.nix` replaces
   `machines/common/attic.nix` (harmonia, substituters, keys, no watch-store); the generator
   makes the harmonia key too and no machine token; port 5000 on tailscale0 for all three.
2. RUN: evaluate the three machines and build the units (H1); a three-VM NixOS test with the
   modules and test secrets from the generator's `--plain` (H2 to H5).

## Success criteria
Every hypothesis holds in one run of the script, with no step done by hand inside the VMs
beyond what a user would do (build, `attic push`).

## Runs

## Conclusion
Draft, for ank to approve. Positive: every hypothesis held in run 2. Harmonia on all three lab
machines shares every build with no push step, no tokens and no second copy, and attic on spirit
runs beside it for pushes from outside (ank's machines, CI), whose paths the lab machines also
get. Separate keys keep the trust apart: ank's machines and CI can trust attic's key without
trusting every lab machine. Two things to know: the peer list must use the tailnet name
(karkinos's hostname is `GPFDA-11A`), and an unreachable machine costs about 30 s per
substituter URL on builds of new paths, so spirit down adds about a minute.
