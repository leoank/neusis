---
id: PHS-20261223-0gtzw8
type: phase
schema_version: 1
title: "Cleanup 3: labs, and the lib in layers"
project: PRJ-0001
status: done
since: 9ffb3c648a1d5bd543459c459d1ce8d39e22a6aa
until: 43416be0795641aab464bc09b050d859f437d93f
commits: [e6f3f524145d0f5a05665a9c291b824e9e52e867, c2846bfd5e1072c29418a134528db4141bd116f3, 1223cabea9809d823cf344d5b6c9f20490ff5991, 43416be0795641aab464bc09b050d859f437d93f, 0a62414206f1b961ac2f8f9701747b5d42a2a43c, 0252e92bd9e6c13097aa1927f9a9d5aa866e06e9]
created: 2026-12-23
author: agent:claude-neusis-cleanup
tags: []
---

## Goal
The lab schema of `docs/cleanup-plan.md` §4.2, the context of §4.4, the lib of §4.6, and no feature left. Plan §5, phase 3; ADR-0039, 0043, 0045.
Check after every commit: `fleet-diff` equal, T0. At the end: T1, the CI matrices before and after are the same JSON, and no lab name under `modules/` outside labs, users, fleet-only modules and fixtures.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] `flake.neusis.labs` and the derived `machines`, filled from today's registries
- [x] The lib in three layers; outputs and checks generated from the labs; the context module
- [x] The OCI image, the VM tests and `curiosity-live` built on `lib.modules.system`; the fixtures are one small fleet through the schema
- [x] Each lab-wiring feature is option defaults read from the lab
- [x] Users flattened to `bundles` and `homes`
- [x] `registry/`, `flake.neusis.features` and `deploy.nix` gone; the workflows iterate over labs (the CLI's schema is phase 6's)
- [x] `users/ank` takes the host's name from `neusis.host.name`

## Notes
- Departures from the plan:
  - A `builder` entry has an `order`, so the machines file keeps its lines in today's order.
  - An option that takes its default from the lab decides in the default's *value* (a `throw` that
    says what is missing), not in whether there is a default: the options must not depend on
    `config`, or evaluation recurses.
  - `neusis-promote` reads the signers at a group's current head, which until the first promotion
    has the old schema; it falls back to `registry.signers.anklab`. Phase 6 removes that.
  - The CLI's schema does not follow yet: `cli/` is untouched before phase 6 (phase 1's notes say
    why). Until then `neusis init` and `neusis add` write the old schema, which this library no
    longer has.
  - The builders add the system's `secrets` module and not the home's, though plan §4.3 and
    ADR-0041 say both: a home without a user key of its own, as ghost001's, must not have it,
    since agenix-rekey takes every home that has `age`. A home bundle imports it.
- What the pre-review found, fixed after this phase: the default branch of a deploy group is
  `deploy/<lab>/<group>` as ADR-0039 says (anklab's two name theirs); a lab's build key and alert
  credentials were declared on machines that had enabled neither user of them (curiosity keeps
  the key by a line in its file, Ank's to remove); two tailnets with secrets of one file name
  shared a key without a word; the OCI base image had the commit's revision in it, so each
  commit made another image.
- `curiosity-live` is in `legacyPackages`, out of every check and of `fleet-diff`. The fix for the
  credentials broke it for two commits (0a62414 to 0252e92); a case evaluates its whole system
  now. Compared once by hand, it differs from `main` in reordered lists only.
- `neusis.auto-update.flake` and `neusis.proot-home.autoUpdate.flake` follow the `url` set beside
  them. The first version took it from the lab only, so a home outside one had to say it twice.
- The CI matrix is the same JSON as before; the promotion plan names canary's two members in
  another order.
- Cases: 473 to 472. What the registries, `mkNeusisOS` and the mesh and update features were
  tested for is tested on labs (`schema`, `build`, `lab-defaults`), mostly under new names; gone
  are the cases about the shape of the registries and the order of role lists.
