# ADR-0050: v1's server capabilities are ported from the lab's repository, then `old_modules/` is removed

Status: accepted (ank, 2026-12-22)
Date: 2026-12-22
Supersedes: ADR-0009 in part (`old_modules/` is no longer kept)

## Context
`old_modules/` is 681 files that no code references, but with the lab's repository it is the
only record of how a multi-GPU lab server is configured: drivers, ZFS, disk layouts, shared
data, lab users. v2 has ported none of it, because its NixOS machines are a small cloud VM and
a laptop (plan §3.3, F12). Ank does not want to redo that work.

[[EXP-20261222-s1wbqp]]: the lab's repository evaluates oppy from rogue, and its values
already differ from `old_modules/`.

## Decision
- Every capability a server like oppy, spirit or karkinos needs is ported first, from
  `carpenter-shen-lab/neusis` (what runs on those servers today), and from `old_modules/` where
  the lab has nothing. Appendix C of the plan is the list.
- Site facts become options with no default. The lab's people and their keys are not copied.
- Then `old_modules/`, `templates/`, dead code and parked modules leave the tree; the `v1`
  branch and tag keep the old tree. Finished specs move to `docs/history/`.

## Consequences
- No machine of Ank's uses the ported modules; their tests and an example server hold them.
- Four of oppy's secrets leave the tree with `old_modules/`; they stay in history.
