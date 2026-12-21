---
id: EXP-20261218-gj3pqx
type: experiment
schema_version: 1
title: "Does attic watch-store work on macOS (rogue's /nix/store): does a path built on rogue reach an attic cache within seconds, with no push by hand?"
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: negative         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261217-06e0c1]
created: 2026-12-18
author: agent:claude
protocols: []
materials: []
tags: [attic, watch-store, darwin]
review: pending
---

## Question
Ank wants an attic watch-store module in neusis that he may enable on some of his machines,
rogue (macOS) among them. [[EXP-20261217-06e0c1]] showed watch-store pushing every new path on
NixOS. Does `attic watch-store` see new store paths on macOS, where /nix/store is its own APFS
volume, and push them without a push by hand?

## Hypothesis and predictions
- H1: a path built on rogue after watch-store starts is in the cache within ~10 s. If false:
  never pushed (the watcher misses the store volume) or only much later.
- H2: paths already in the store when it starts are not pushed (it watches, it does not sync).

## Plan
1. RUN on rogue, nothing installed: a throwaway atticd (sqlite, local storage) on
   127.0.0.1:18080 in a temporary directory, an admin token from atticadm, a cache, `attic
   watch-store` as ank; build a trivial aarch64-darwin derivation with a fresh nonce and poll
   the cache for its narinfo; then stop everything and delete the directory.

## Success criteria
H1 and H2 hold in one run.

## Runs
- [[RUN-20261218-gj5tyn]] on rogue: watch-store pushed nothing in three runs (no `<path>.lock` appears in /nix/store during a build there); a post-build-hook running `attic push` had the path in the cache in 6 s
- [[RUN-20261218-h2wtg9]] the module's post-build-hook on rogue: builds return in 2-3 s and their outputs (up to 27 MB) are in the cache a second later; with attic down the build still succeeds

## Conclusion
Draft, for ank to approve. Negative for watch-store on macOS: on rogue it never pushed a new
path, since the lock file it waits for does not appear in the store there. Nix's
`post-build-hook` with `attic push` works on rogue, so the neusis attic module pushes with
watch-store on NixOS ([[EXP-20261217-06e0c1]]) and with the hook on darwin.
