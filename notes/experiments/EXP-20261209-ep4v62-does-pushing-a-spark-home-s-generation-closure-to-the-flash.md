---
id: EXP-20261209-ep4v62
type: experiment
schema_version: 1
title: Does pushing a spark home's generation closure to the /flash lab cache at switch let another spark substitute everything neusis builds itself, at an acceptable cost in push time and /flash quota?
project: PRJ-0001
status: active           # planned | active | paused | concluded | abandoned
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-09
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
The spark homes (ADR-0028) build on each spark and never push, so every spark compiles what
cache.nixos.org lacks. On 2026-12-09 lgspark4 and lgspark5 both compiled saarthi from source,
although lgspark1 had built the same path a day earlier. The lab cache on `/flash`
(ADR-0027) is filled only by explicit `push_closure`. Its newest entry was from 2026-12-03,
714 MB in all.

Two changes are proposed:
- `launcher switch` pushes the new generation's whole closure to the lab cache, signed with
  `lmb-cache-1`.
- A `neusis-cache-push <path or installable>…` command in the homes, for Ank and agents.

Is that worth it? Measure:
- how big a home's closure is, and how much of it is new to the cache;
- how long the push takes, the first time and for a later generation;
- whether another spark then substitutes everything neusis builds itself;
- whether the cache stays well under `/flash`'s 200 GB starting quota.

## Hypothesis and predictions
- **H1: a pushed generation leaves another spark nothing to compile.** A spark building the
  same or a sibling home (`ank@lgspark5` from lgspark4) then compiles nothing. Its dry run lists
  only derivations nix never substitutes (home-manager's file trees, the activation script,
  small `writeText`s), and every compiled package as fetched. If H1 is false, some compiled
  package (saarthi, kalam's packages) still shows as "will be built": for example, a signature
  or trust problem, or paths nix won't take from a file cache.
- **H2: the cost is acceptable.**
  - A home closure is 2–6 GB of NAR. The first push writes all of it, since a file cache must
    hold whole closures (EXP-20261202-rabxdn), and takes 1–5 minutes to `/flash`.
  - A sibling or later generation adds well under 1 GB and takes under a minute.
  - Three sparks plus a few generations within the 30-day prune stay under 30 GB.
  - If H2 is false, a home is over 10 GB, or a push takes over 10 minutes, or the increments
    are large. Pushing at every switch would then threaten the quota or make switches slow.
- **H3: the command works for flake outputs and plain paths.** `neusis-cache-push`, given a flake
  output or a store path inside a spark home, copies its closure signed, and another spark
  fetches it.

## Plan
1. On lgspark5, with all three sparks switched to the same commit: record the cache's size
   and path count. Push lgspark5's current generation closure with the template's
   `push_closure`, outside proot. Record the closure's NAR size, the paths and bytes the cache
   gained, and the time.
2. On lgspark4: `nix build --dry-run` of `ank@lgspark5`'s activation package from the same
   commit. Count "will be built" against "will be fetched", and list what is still built.
3. Push lgspark4's own generation and record the increment, as the sibling case.
4. H3 waits for the command, which is built after this run. A second run checks it from inside a
   home: push a small flake output, then fetch it on another spark.
5. Clean up: nothing to remove. The pushed paths are wanted, and the prune ages them out.

## Success criteria
- H1: the dry run on lgspark4 builds no compiled package (each "will be built" is a
  non-substitutable derivation).
- H2: first push ≤ 5 min and ≤ 6 GB; the sibling increment ≤ 1 GB; the cache after this run
  ≤ 15 GB.
- H3: the command's push is fetched by another spark, signature checked.

## Runs
- [[RUN-20261209-epdpq3]] lgspark5's generation pushed, then lgspark4's.
  - **H1 holds:** after lgspark5's push, lgspark4's dry run of `ank@lgspark5` builds nothing
    and fetches 11 paths (469 KiB).
  - **H2, partly:** the closure is 18.7 GB of NAR (6.4 GB compressed), not 2–6 GB. The first
    push took 832 s. The sibling push of 12 new paths took 452 s, spent asking the cache about
    6,660 paths the spark had never looked up there. A repeat takes 9 s, and 2 s without
    touching every narinfo, which is unnecessary.
  - **The cache:** 7.2 GB compressed, of a 200 GB quota.
- [[RUN-20261209-g8v8hx]] (planned) the command and the push at switch: lgspark1 switches (its
  first push) and lgspark4 again (a warm push), `neusis-cache-push .#default` inside lgspark4's
  home, and lgspark5 fetches that output.
- [[RUN-20261209-epdpq3]] compute run, not yet described
- [[RUN-20261209-g8v8hx]] compute run, not yet described

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
