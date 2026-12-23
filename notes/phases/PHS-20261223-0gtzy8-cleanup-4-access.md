---
id: PHS-20261223-0gtzy8
type: phase
schema_version: 1
title: "Cleanup 4: access"
project: PRJ-0001
status: done
since: 43416be0795641aab464bc09b050d859f437d93f
until: 8cce48a1088ebc5f54d52eda2c94ce12520c1898
commits: [8cce48a1088ebc5f54d52eda2c94ce12520c1898]
created: 2026-12-23
author: agent:claude-neusis-cleanup
tags: []
---

## Goal
The access model of `docs/cleanup-plan.md` §4.5, with today's accounts coming out of it unchanged. Plan §5, phase 4; ADR-0042.
Check: `fleet-diff` equal, or differing by exactly the group names a machine lacks; T0, T1, the Cedar check.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] The permission catalogue, with the accounts module's permissions and `nix-trusted`
- [x] `labs.<lab>.access`, `lib.access.decide` and `matrix`, the schema errors and the invariants
- [x] Accounts built from decisions
- [x] Today's fleet expressed in it; the four role lists and the role table gone
- [x] The Cedar check, and a pinned matrix for the fixtures
- [x] Fixtures for the cases EXP-20261222-s1waj4 found unhandled

## Notes
- Departures from the plan:
  - `lib.modules.accounts` is a module, `accounts`, in the default set, so the catalogue and the
    accounts are in one place and a machine can add a permission.
  - An account exists where a binding names the user, also when a forbid leaves them nothing: it is
    then closed, not removed, so that taking access away deletes no home.
  - A permission is declared whether or not its capability is enabled, so a role can name it on
    every machine; its groups apply where the machine has them.
  - Ank is not given `nix-trusted`: he is trusted through `@wheel` as before, and naming him would
    change `nix.conf`.
- The Cedar check (`run-access-cedar`) puts every user, permission and machine of the fixtures and
  of the fleet to `cedar`: 67 decisions, none disagree.
- Cases: 472 to 481: the invariants, the pinned matrix, `explain`, and what each permission gives.
