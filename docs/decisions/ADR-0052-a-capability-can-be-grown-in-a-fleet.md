# ADR-0052: A capability can be grown in a fleet and moved into the library, proven by equal derivations

Status: accepted (ank, 2026-12-22); the namespace rule is proposed
Date: 2026-12-22

## Context
New capabilities start where they are needed, in a fleet. After the split (ADR-0038) that is
another repository, so moving one into the library has to be a change of place, not a rewrite.

[[EXP-20261222-sxjjm0]]: a consumer runs its own cases with the library's harness.
[[EXP-20261223-03nxx8]]: a capability moved from a fleet into the library leaves the machine
the same derivation when the library's nixpkgs follows the fleet's, and not otherwise.

## Decision
- Wiring that connects the fleet's own services uses the fleet's namespace and never moves. A
  capability that could serve another lab is written under `neusis.<capability>` from the
  start *(proposed)*, in the library's shape and by its rules.
- The move: the fleet bumps neusis to the commit before the one that adds the capability, on
  its own; then, in one commit, bumps to the one that adds it and deletes its copy. The
  comparison across that second commit shows every root equal.
- `flakeModules.testing` gives fleets the harness and the inert test.

## Consequences
- If neusis ships a module of a name the fleet already uses, the next lock bump fails with
  "option declared twice", which is the signal to move or rename.
- A fleet module cannot add a field to the lab schema; it takes its data as its own options.
