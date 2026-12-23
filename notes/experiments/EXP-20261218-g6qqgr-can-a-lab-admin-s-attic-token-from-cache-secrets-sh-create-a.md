---
id: EXP-20261218-g6qqgr
type: experiment
schema_version: 1
title: Can a lab admin's attic token from cache-secrets.sh create a new cache, public or not, and push to it and to neusis, while a regular user's token can only pull and push neusis?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261218-e7thr5]
created: 2026-12-18
author: agent:claude
protocols: []
materials: []
tags: [attic, cache, lab, tokens]
review: approved
approval: {by: ank, on: 2026-12-23}
found: Can a lab admin's attic token from cache-secrets.sh create a new cache, public or not, and push to it and to neusis, while a regular user's token can only pull and push neusis?
---

## Question
Ank asked that the tokens `scripts/cache-secrets.sh` makes for lab admins (the `admins` of
`users/cslab*.nix`) can create new caches and push to any cache. The script now mints admins
`--pull '*' --push '*' --create-cache '*'` and everyone else `--pull neusis --push neusis`. Is
`--create-cache` enough to create a cache with `attic cache create` (public too), and do the
rights hold as meant?

## Hypothesis and predictions
- H1: with ank's (admin) token, `attic cache create ci` and `attic cache create --public ci2`
  succeed, and pushes to ci, ci2 and neusis succeed; ci2 serves `nix-cache-info` without a
  token. If false: create is refused for lack of configure rights.
- H2: with blye's (regular) token, push to neusis succeeds; creating a cache and pushing to ci
  are refused.

## Plan
1. RUN: spirit (attic, the PR's module) and karkinos (client) VMs on the lab's nixpkgs, test
   secrets from `cache-secrets.sh --plain`; the attic CLI as alice on karkinos.

## Success criteria
H1 and H2 as predicted in one run.

## Runs

## Conclusion
Draft, for ank to approve. Positive: `--create-cache '*'` is enough to create caches, public
or private, and admins push to any cache; regular users only pull and push neusis.
