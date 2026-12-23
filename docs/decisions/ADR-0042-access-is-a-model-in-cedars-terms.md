# ADR-0042: Access is a model of users, permissions and machines with permits and forbids, in Cedar's terms, resolved in Nix and checked against cedar

Status: accepted (ank, 2026-12-22); the permission catalogue and the invariants are proposed
Date: 2026-12-22
Supersedes: roles in ADR-0003; `future-considerations.md`

## Context
A role is a fixed list of Linux groups in the lib, applied to a whole registry. Six of the
admin role's eight groups do not exist on ghost001, darwin ignores roles, "locked" is a role
though it is the state of an account, and a user who is admin in one registry and locked in
another keeps `wheel` ([[EXP-20261222-s1waj4]]).

Alternatives considered:
- **Expose the role table as an option** (`future-considerations.md`): more roles, the same
  weaknesses.
- **Cedar as the source of truth now**: Nix evaluation cannot call it. It is the candidate
  for a later phase, when resources other than machines are covered.

## Decision
- A principal is a user, an action is a permission, a resource is a machine in a lab. A
  binding permits a role's permissions to users on machines or the whole lab; a forbid wins
  over every permit; nothing is permitted by default (plan §4.5).
- What a permission does (groups, sudo, nix trust) is declared by the module that gives it a
  meaning. A user permitted anything on a machine has an account there, with the groups the
  machine really has.
- Resolution is pure Nix, for accounts only in this phase. A check exports the model as Cedar
  policies, entities and schema, runs `cedar validate`, and compares `cedar authorize` with
  the Nix resolver over the whole matrix, as [[EXP-20261222-s1wb5g]] did.
- Nothing Cedar cannot express goes into the resolver.

## Consequences
- A role can differ by machine without a second registry, and a closed account is a rule
  that says so.
- Secrets, builders, caches and tailnets as resources, attributes and conditions are a
  separate plan after the migration.
