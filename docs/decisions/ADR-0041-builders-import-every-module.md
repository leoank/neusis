# ADR-0041: The builders import every neusis module; a module is inert until enabled, and a test holds that

Status: accepted (ank, 2026-12-22)
Date: 2026-12-22
Supersedes: "machines import modules" in ADR-0005

## Context
A machine file imports up to three things per capability (the upstream module, the neusis
module, a feature); ghost001 has 30 import lines (plan §3.3, F3).

[[EXP-20261222-r735pr]] imported all neusis modules of a class, with home-manager, agenix,
agenix-rekey and comin, into a bare machine and a bare home; [[EXP-20261222-s1w9ks]] tried the
other upstream modules one at a time; [[EXP-20261223-10rmbz]] imported everything together. The
derivations did not change, with five exceptions: `tailscale` acted on darwin when imported (a
bug, fixed since), agenix-rekey asserts a master identity, the home `secrets` module is on by
default, the tools exported apart cannot be imported beside the umbrella that imports them, and
mac-app-util changes a home.

## Decision
- `nixosModules.default`, `darwinModules.default` and `homeModules.default` hold every
  neusis module of that class with the upstream modules it needs. The builders import them,
  and a consumer's own from `flake.neusis.modules.{nixos,darwin,home}`.
- A machine file or a home bundle only enables things and sets data.
- A module changes nothing until its `enable` is set. The inert test compares the root
  derivation of the bare fixture with the fixture that imports the whole set, per class.
- Not in the default sets: agenix, agenix-rekey and the neusis `secrets` modules, which the
  builders add for a lab that declares its secrets; and mac-app-util, imported by name.

## Consequences
- Every machine evaluates every module's options.
- A module that acts on import breaks the inert test, not a machine.
- Supersedes ADR-0005's division of labour between modules and features together with
  ADR-0045; its first rule (options in, nothing until enabled) stays and is now checked.
