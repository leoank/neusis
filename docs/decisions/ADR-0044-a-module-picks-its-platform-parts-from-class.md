# ADR-0044: A module picks its platform parts from `_class` and imports the upstream module it sits on

Status: accepted (ank, 2026-12-23)
Date: 2026-12-23
Supersedes: ADR-0004

## Context
ADR-0004 had a cross-platform module test `options ? systemd`, and left the import of the
platform's upstream module (comin, agenix, home-manager) to the machine, because `pkgs` is
not available to `imports`.

[[EXP-20261222-qkqyyn]] found that `_class` is a module argument on NixOS, nix-darwin and
home-manager (`nixos`, `darwin`, `homeManager`) and that `imports` may depend on it.

## Decision
- A system module takes `_class` and chooses both its platform keys and its imports from it,
  for example `imports = [ inputs.comin."${_class}Modules".comin ];`.
- No machine file imports an upstream module that a neusis module needs.
- A module for one platform declares `_class`, so importing it into the other fails with a
  clear message.

## Consequences
- One import, then none (ADR-0041), per capability in a machine file.
- The reason behind ADR-0004 stands: the choice of keys is made before config is known.
