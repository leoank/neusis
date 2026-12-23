# ADR-0043: The lib is three layers: queries, module lists, evaluators

Status: accepted (ank, 2026-12-22); the function names are proposed
Date: 2026-12-22

## Context
`mkNeusisFlake` turns registries into three sets of configurations through private helpers.
Whatever needs a variant (the OCI image, the VM tests, curiosity's live disk) rebuilds the
pipeline, and the NixOS and darwin builders are near copies that take nine named arguments
copied out of the machine entry, some of them ignored (plan §3.3, F13).

## Decision
- **Queries** return data from `flake.neusis` (`lib.labs.*`, `lib.access.*`).
- **Module lists** return `[ module … ]` for whoever evaluates (`lib.modules.*`).
- **Evaluators** return a configuration (`lib.build.{nixos,darwin,home}`), and
  `lib.build.fleet` returns all three output sets.
- Each layer is usable without the next. Functions take the schema's own values, a machine
  entry or a user, not lists of arguments copied out of them.
- Declaring `flake.neusis.labs` is enough to get the configurations and their checks.

## Consequences
- A variant takes a module list and adds to it.
- `mkNeusisOS`, `mkNeusisDarwinOS`, `mkNeusisFlake` and the role-named aliases go, with no
  replacement under the old names (ADR-0038).
