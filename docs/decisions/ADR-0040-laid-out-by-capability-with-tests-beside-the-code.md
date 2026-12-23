# ADR-0040: The library is laid out by capability, with tests beside the code

Status: accepted (ank, 2026-12-22)
Date: 2026-12-22
Supersedes: "names carry no meaning" in ADR-0002; the mirrored test tree in ADR-0007

## Context
ADR-0002 adopted the dendritic mechanism (every file is a module, auto-imported) but the
tree stayed sorted by kind of output: `agnosticModules/`, `homeModules/`, `features/`,
`registry/`, `lib/`, `packages/` and a mirrored `tests/`. Auto-update lives in ten places
(plan §3.3, F1). The question a change asks is "where is everything about tailscale?".

ADR-0007 chose a mirrored test tree over tests beside the code to keep the live tree
uncluttered; the cost was a second tree to keep in step with the first.

## Decision
- One directory per capability under `modules/`, holding whatever it has of: the system and
  home modules, lib helpers, packages, its CLI extension, data, `<name>.test.nix` beside each
  source file and `<name>.vm.nix` for a VM test.
- Three directories are not capabilities: `flake/` (this repository's plumbing), `core/`
  (schema, lib, builders, access) and `testing/`.
- `_` in a file name means "not a module: data or a helper". Nothing is parked in the tree;
  git history parks.

## Consequences
- File moves cannot change a machine: the source path reaches none
  ([[EXP-20261222-qmvy51]]).
- Paths in `docs/`, code comments, the workflows and the site's generator change with the
  files (plan, appendix B).
