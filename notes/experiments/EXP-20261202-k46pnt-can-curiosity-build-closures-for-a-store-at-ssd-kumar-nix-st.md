---
id: EXP-20261202-k46pnt
type: experiment
schema_version: 1
title: Can curiosity build closures for a store at /ssd/kumar/nix/store and lgspark1 substitute them from our own cache, without root, and what does a nixpkgs bump cost?
project: PRJ-0001
status: abandoned         # planned | active | paused | concluded | abandoned
review: pending
outcome: inconclusive     # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-jvnbcp]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
S3 of [[PHS-20261202-jt9nf7]]. If `/nix/store` cannot appear on lgspark1, we can give up on
it and keep a store at a path we may write: `/ssd/kumar/nix/store` (local NVMe, persistent,
[[EXP-20261202-jvnbcp]]). cache.nixos.org has nothing for that path, and building on lgspark1
itself is serial, unsandboxed and fails on flaky upstreams (report §2-3). But curiosity (our
N1X, aarch64-linux, 20 cores, root and user namespaces) can build the same derivations
sandboxed, with that store dir, and serve them as a binary cache. Does that work end to end
without root on lgspark1, and what does it cost: how long does curiosity take for `hello`, the
Python dev shell and the home-manager config (the cost of every nixpkgs bump), how big is the
cache, and do the results run natively on lgspark1?

## Hypothesis and predictions
H1: as an unprivileged user on curiosity, `nix build --store
'local?root=/var/tmp/lgspark-s3/root&store=/ssd/kumar/nix/store'` builds a closure from
scratch, sandboxed, starting from the bootstrap tools. If false (Nix refuses a chroot store with
a non-default store dir, or the bootstrap assumes `/nix/store`), S3 needs root on curiosity or
is dead.
H2: lgspark1 evaluates the same flake to the same paths, so with the cache as its only
substituter a dry run shows 0 to build, and the substituted programs run natively (no
proot), including `import numpy` in the dev shell.
H3: the report counted 229 / 1528 / 2396 derivations for hello / pydev / home-manager. We
expect curiosity to need roughly 30-60 min for `hello` (mostly the stdenv bootstrap, shared by
everything after it) and a few hours for the home-manager closure, which is then the price of a
nixpkgs bump.

## Plan
1. `notes/runs/RUN-20261202-k46qd1/run.sh hello` from the repo root on rogue: on curiosity (as
   ank) build the pinned `hello` (nixpkgs `31ecbaca`, as the test flakes) into a chroot store
   whose logical store dir is `/ssd/kumar/nix/store`, timed, with the count of derivations built;
   copy the closure into a signed `file://` cache with that store dir; relay the cache through
   rogue to `/ssd/kumar/s3/cache` on lgspark1; there, with the static nix of
   [[EXP-20261202-jvnbjz]] and `NIX_STORE_DIR=/ssd/kumar/nix/store`, dry-run (expect 0 to build),
   substitute, and run `hello` natively.
2. The same for `pydev` (the report's Python dev shell; run `import numpy, scipy, pandas,
   matplotlib` natively) and `hm` (the report's home-manager activation package).
The signing key stays on curiosity (`/var/tmp/lgspark-s3/key.sec`); only the public key
travels.

## Success criteria
H1 and H2 hold for all three targets: S3 is a working fallback, and the build times and cache
sizes go into the admin request as the cost of doing without `/nix/store`. If H1 fails,
record why; if H2 fails (paths differ), find what in the evaluation depends on the host.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-k46qd1]] hello built on curiosity for `/ssd/kumar/nix/store` in 49 min and substituted and run natively on lgspark1; the dev shell and home-manager builds stopped at tzdata's `now.ck` test on curiosity

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.

Abandoned on 2026-12-02 by Ank's decision: curiosity is not to become the build machine; the
sparks themselves are to build. What it showed before it stopped ([[RUN-20261202-k46qd1]]):
- H1 held for `hello`: an unprivileged chroot store on curiosity with the store dir
  `/ssd/kumar/nix/store` builds a closure from the bootstrap tools, sandboxed (229 derivations,
  49 min, most of it the stdenv bootstrap).
- H2 held for `hello`: lgspark1 evaluates the same flake to the same paths (0 to build),
  substitutes from a signed `file://` cache and runs the result natively, with no root.
- Useful beyond S3: a fixed-output source can be taken from cache.nixos.org into a store with
  another store dir, because its path depends only on the store dir, name and hash; `nix store
  add` of the same content lands at the expected path. That sidesteps flaky upstreams (savannah
  answered 502/504 all evening), and any spark store outside `/nix/store` can use it.
- H3 (cost per nixpkgs bump) was not measured: the dev shell and home-manager builds stopped
  at nixpkgs' tzdata test (`now.ck`) on curiosity.
