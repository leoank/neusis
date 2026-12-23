# ADR-0038: neusis is a library; the fleet moves to a repository of its own, rebelfleet

Status: accepted (ank, 2026-12-22)
Date: 2026-12-22
Supersedes: the goal "be a library as well as a fleet" in `architecture.md`

## Context
neusis is a library and one person's fleet in the same tree, mixed in both directions:
library modules carry Ank's defaults, and fleet files define library-shaped options and
programs. The consumer surface is tested only from inside neusis's own flake, no real
consumer exists, and both `examples/` had stopped evaluating without anyone noticing
(`docs/cleanup-plan.md` §3.3, F5 and F6).

Alternatives considered:
- **Keep one repository and separate the two by directory.** Nothing then forces the
  library to work from outside; the staging in phase 5 of the plan is this, as a step.
- **Rewrite the public history** to remove machine files, host names and encrypted
  secrets. It has been public; removing it now un-publishes nothing.

## Decision
- neusis (public, this repository) is modules, the lab schema, builders, the access model,
  the CLI and tests. It names no lab, host, person or repository URL.
- The fleet moves to `leoank/rebelfleet` and consumes neusis as any lab's repository would.
  Its old `master` becomes the branch `v1`; the fleet starts on a fresh `main` with no
  carried history, and the repository becomes private.
- Names break freely: no compatibility aliases.
- What neusis's history already holds stays published. Ank rotates the secrets after the
  cutover, from a list in rebelfleet's runbook.

## Consequences
- The fleet is the proof that the library works for someone else.
- A change to a module's behaviour reaches a machine through a lock bump in the fleet.
- A private fleet repository has readers on every host that need a credential or have to
  stop needing one; that is rebelfleet's to decide.
- Until the cutover the fleet stays here, and every step before it leaves the machines
  unchanged (ADR-0046).
