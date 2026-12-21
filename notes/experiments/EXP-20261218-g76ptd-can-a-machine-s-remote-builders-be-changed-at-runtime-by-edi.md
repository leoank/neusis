---
id: EXP-20261218-g76ptd
type: experiment
schema_version: 1
title: "Can a machine's remote builders be changed at runtime by editing a file Nix reads through 'builders = @file': does Nix read the file fresh for each build without a switch or daemon restart, and does a line's host-key column stand in for known_hosts?"
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-18
author: agent:claude
protocols: []
materials: []
tags: [builders, distributed-builds, runtime]
review: pending
---

## Question
Ank wants to add and remove remote builders on rogue, ghost001 and his other machines at
runtime (the tailnets are being switched), with the runtime file as the whole list: seeded
from `registry/builders` and then owned by him. The plan rests on Nix reading `builders =
@<file>` itself on every build. Nix 2.34's `expandBuilderLines` (src/libstore/machines.cc)
splits the setting on newlines and `;`, drops `#` comments, reads each `@file`, and skips a
missing one; when it runs is not in that function.

## Hypothesis and predictions
- H1: an edit to the file takes effect on the next build with no switch and no daemon restart:
  a builder added is used, a removed one is not. If false: the old list until a restart.
- H2: `@A;@B` uses the builders of both files; a missing `@file` is skipped.
- H3: the eighth column (base64 of the host's public key) lets root reach a builder its
  known_hosts does not list (spirit by tailnet IP); a wrong key there is refused.

## Plan
1. RUN on rogue (Nix 2.34.9), nothing on the machine changed: builders files in a temporary
   directory, passed per command as `--builders @…` (ank is a trusted user, so the daemon uses
   it), `--max-jobs 0` so nothing builds locally; trivial `/bin/sh` derivations with a fresh
   nonce for x86_64-linux (spirit, oppy) and aarch64-linux (ghost001); the builder each used
   read from Nix's "building … on" line. The real `/etc/nix/remote-build-key`.

## Success criteria
H1 to H3 as predicted in one run; then the module sets `builders = @<runtime file>`.

## Runs
- [[RUN-20261218-g8gf2f]] on rogue: edits to a builders file took effect on the next build, `@A;@B` used both and skipped a missing file, and the host-key column admitted spirit by IP with its key and refused a wrong one
- [[RUN-20261218-ghyhd0]] aborted, never run: made here by mistake for the watch-store question ([[EXP-20261218-gj3pqx]])

## Conclusion
Draft, for ank to approve. Positive: Nix reads `@file` builders on each build, so a
root-owned file Nix points at can be edited at runtime with no switch or restart; each line
can carry its host's key, so a builder added at runtime needs no known_hosts entry.
Unchecked here: the same with the setting coming from nix.conf rather than `--builders`
(same parsing; the module's VM test covers it).
