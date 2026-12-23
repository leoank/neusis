# ADR-0048: Library code closes over its own flake, flakeModules take the neusis flake as an argument, and a consumer owns three pins

Status: accepted (ank, 2026-12-23)
Date: 2026-12-23

## Context
A file imported through `flakeModules.default` is evaluated in the consumer's flake, so its
`self` and `inputs` are the consumer's; everything else is reached as `inputs.neusis.<output>`
and sees neusis's. Modules reach flake-level things three ways (closure, `inputs` and
`outputs` specialArgs), some in one file, and several read packages from `outputs` that a
consumer's outputs lack (plan §3.3, F6 and F7).

[[EXP-20261222-s1wat4]] built a consumer's machine from the consumer's nixpkgs with the
library's module and the upstream module it imports, though the consumer had no such input.

## Decision
- Every file closes over the `self` and `inputs` of the flake it is defined in. The builders
  pass no `inputs` or `outputs` specialArgs.
- `flakeModules` take the neusis flake as an argument (`import ./_x.nix { neusis = self; }`),
  so a file names its two sources.
- The consumer owns nixpkgs, home-manager and nix-darwin. Everything else a neusis module
  needs comes from neusis.
- A module that needs the flake's inputs as data takes them as an option the builders fill.

## Consequences
- A consumer who wants its packages equal to the library's makes neusis's nixpkgs follow its
  own ([[EXP-20261223-03nxx8]]).
- A machine file that read `inputs` from its arguments closes over them instead.
