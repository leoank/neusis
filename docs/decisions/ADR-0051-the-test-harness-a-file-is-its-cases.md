# ADR-0051: The test harness: a file is its cases, groups are named by path, and `neusis test` selects what a change reaches

Status: accepted (ank, 2026-12-22)
Date: 2026-12-22
Supersedes: the conventions in ADR-0007 (its ladder stays)

## Context
The harness works and has grown without a design: a test file is mostly wrapper, group names
restate directories by hand, the three evaluators have three shapes, checks are named five
ways, and the runner can run everything or nothing (plan §3.3, F16).

[[EXP-20261222-szeftz]]: the module system knows the one file that defines each group, and a
run costs 1.8 s before its first case and 95.5 s for all 474.

## Decision
- A test file declares its cases as a function of the context (`t`, one `pkgs`, `lib`). The
  harness names the group after the file's path.
- The helpers have one shape: `t.eval.{nixos,darwin,home,machine,fleet}`, `t.inert`, `t.vm`,
  `t.fixtures`; a capability's own helper is reached under its name (`t.builds.seeded`).
- Check names are `<kind>-<name>` with the kinds `nixos`, `darwin`, `home`, `pkg`, `vm`,
  `stack` and `run`.
- `neusis test` runs eval tests and checks. `--changed` selects eval tests by location (the
  changed capability and the directories that mention it; everything for the core, the
  harness or the lock) and checks by which derivations differ.
- CI and the end of a phase run everything.

## Consequences
- Selection by location can miss a dependency nobody names; that is why CI does not use it.
- A consumer gets the same harness with its own pins (`flakeModules.testing`).
