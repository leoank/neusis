# ADR-0029: curiosity follows the canary branch with rogue, left out of CI

Status: proposed (the choice is Ank's, 2026-12-07; this text awaits their review)
Date: 2026-12-07
Supersedes: the `live` deploy group in ADR-0020 (curiosity alone on `deploy/live`); the rest of
ADR-0020 stands.

## Context
ADR-0020 put curiosity alone in a `live` deploy group with `ci = false`: its build compiles the
N1X kernel, which CI must not do, and a slow or failing build must not hold back canary or
stable. `deploy/live` moved with every green `main`, so curiosity had a branch of its own that
no other machine ran first. Ank wants curiosity on the same branches as the rest of the fleet;
of those, canary (rogue's, no soak) rather than stable (a day behind it).

`ci` was a per-group switch, so curiosity could not join a CI-gated group without CI building
its kernel and making the group wait on that build.

## Decision
- A deploy group gets `notInCi`, a list of its own members CI leaves out: no checks and no
  matrix entry, as `ci = false` does for a whole group (`lib.autoUpdate.ciMatrix`, `notInCi`;
  `checkGroups` rejects a name that is not a member).
- curiosity joins `canary` beside rogue with `notInCi = [ curiosity ]`; the `live` group goes.
  comin on curiosity follows `deploy/canary` (and `testing-curiosity`, as before).

## Consequences
- curiosity gets each commit when rogue does, once the gates pass; the gates still build only
  rogue for canary, so a commit that breaks only curiosity still promotes, and fails in comin on
  curiosity (which emails it), as under `live`.
- stable's soak counts rogue's time on canary, not curiosity's.
- `deploy/live` stops moving; it can be deleted once curiosity runs from `deploy/canary`.
- The per-group `ci` switch stays for a group that is wholly out of CI.
