# ADR-0046: A refactor step is proven by equal derivations, not argued

Status: accepted (ank, 2026-12-23)
Date: 2026-12-23

## Context
The library's restructuring touches every module while the fleet runs from it. Tests compare
chosen values, so they cannot say that nothing else changed.

[[EXP-20261222-qmvy51]] found that the flake's source path reaches no machine or home, that a
docs-only change and a moved module leave every root's `drvPath` identical, and that a real
change is caught and located, in about a minute.

## Decision
- `nix run .#fleet-diff -- <base> WORKTREE` instantiates every system, home and package of two
  trees and compares them; `--checks` adds the checks.
- A step that claims to change nothing shows every root equal. A step that changes something
  on purpose lists the derivations allowed to differ (`--expect`), and nothing else may.
- A step that cannot be made equal stops until the difference is explained.
- One difference is accepted without a list (`--allow-reorder`; ank, 2026-12-23): the module
  system merges lists in import order, so moving an import reorders a system's packages. A
  derivation counts as reordered only when it holds the same elements and no two packages that
  changed places supply the same file.
- Extends ADR-0007; it does not replace a rung of the ladder.

## Consequences
- It says nothing about a capability no machine uses; tests and examples carry those.
- `system.configurationRevision` is null in the compared trees, so it needs a test of its own.
