---
id: PHS-20261223-0gv02x
type: phase
schema_version: 1
title: "Cleanup 5: layout, and the fleet staged apart"
project: PRJ-0001
status: done
since: 8cce48a1088ebc5f54d52eda2c94ce12520c1898
until: 89c237687c370a2039d2ba4bc3f908f6384f4856
commits: [e30f736e1857449e0be5843fd9f18c07b464d1e3, 0f7e01fafc05a3593cdcf9012b84f7ecd3a3809f, 7991412bf2978e5986a8ebd722d3349290c729c4, ad8395c78736ee8628a1276e2a8b7efa060d098f, d3ef1ef4447f5aa18de42f00f62dea652b7d56f3, 228b44155413fa050ef33e1f4915eb4ef44e2c3c, f2e475ff9b5220434e4848e88dd01e63633a9a91, d9aa341207a3705d8afde585a81a0a6d95575898, eec6d711b0416faa363baf573cb0817f345b3d90, 786258163621a675067d6ed1a18acf351028a7c8, adc169c7391a5d2ea2bb3c990fc6a8b440cf8d73, 89c237687c370a2039d2ba4bc3f908f6384f4856, 3565075ea2445766da6e4f2a7916a6b0c5e6d7fa, f37e51f9dc0a5a8d879a31ace5b7a37e6f4d2cf1]
created: 2026-12-23
author: agent:claude-neusis-cleanup
tags: []
---

## Goal
The tree of `docs/cleanup-plan.md` §4.7, and the fleet separated inside this repository so that leaving is a copy. Plan §5, phase 5; ADR-0040, 0048, 0051.
Check after every commit: `fleet-diff` equal, T0. At the end: T1, the example check, the library-alone job, M6's grep.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] The harness: the flake-level `tests` option, the context, groups named by path
- [x] The library in capability directories, tests beside sources and in the cases-only shape
- [x] The fleet in a second import root, `fleet/`
- [x] Personal defaults out of library modules; library-shaped code out of the fleet
- [x] `flakeModules` take the neusis flake as an argument, `flakeModules.testing` among them; `examples/minimal` evaluated and tested in CI
- [x] The M6 test and the library-alone job
- [x] The checks renamed to one scheme, with the workflows that read them

## Notes
- Departures from the plan:
  - The library moved in one commit, and the tests took the cases-only shape in one more, not two
    commits per capability: the moves are mechanical, a file's old and new path are in one
    diff, and each step is compared as a whole. Case names are the same before and after (486).
  - `hammerspoon.test.nix` is one level up, in `modules/`: the module installs its whole directory
    as the config, so a test beside it would be installed too.
  - A group whose path starts with `test` is published as `./testing/…`: nix-unit takes any name
    starting with `test` for a case.
  - `examples/minimal` has no lock. A lock inside the library's repository pins a library commit
    that is always behind; `.github/scripts/example.sh` writes one from neusis's own pins.
  - The M6 test leaves out four files that are installed as they are, so that no machine changes:
    `neusis-promote.sh`, kanata's `custom.kbd`, the proot launcher, and `hammerspoon.nix`. Phase 6
    empties the list. Input URLs (`github:leoank/…`) are allowed: that is where the code is.
  - M1 is tested as: an option `neusis.<name>` is declared by a file in `modules/<name>/`, `<name>`
    is an export, and an export has such options but for four that are listed.
  - A VM test gets `vmTest`, a perSystem argument, not `t.vm` (ADR-0051): it is a check, written
    in `perSystem.checks`, where the context of the cases does not reach.
- `modules/secrets/anklab` and `modules/secrets/bootstrap` are links into `fleet/secrets/`, for the
  two programs that read those paths at run time (`neusis-ts-authkey`, `neusis cloud bootstrap`)
  and may not change before phase 6. No evaluation reads them: a first version was broken and no
  check saw it.
- Identifiers of signed copies default to `org.neusis.*`; rogue and Ank's home keep
  `dev.leoank.*`, or macOS would ask for every grant again.
- The harness gives a flake an inert case for what it lists in `flake.neusis.modules`.
- `examples/minimal` first passed on a Mac without its machine being evaluated: `nix flake check`
  skips other systems. The home lacked a git identity. example.sh checks all systems now.
- A configuration of no lab (an installer image) was an error in `checks`; it is no check now.
- The library alone: on the tree without `fleet/`, T0 passes on both sets (391 cases) and every
  check instantiates (T1), checked by hand on 2026-12-23; the CI job has not run yet.
- `gh-pages` has commits of its own that follow the new layout. They read paths that only exist
  here, so push `gh-pages` right after `main`.
- End of phases 2 to 5, on 89c2376. `fleet-diff main HEAD` over the 69 systems, homes and
  packages: the machines and homes differ from `main` in reordered lists only (20 derivations),
  and the packages `neusis-promote`, `neusis-test` and `write-flake` as the commits say. T1: 30
  checks on aarch64-darwin, 42 on each Linux. T3: the seven VM tests pass on oppy and spirit.
- Cases: 481 to 494: the harness's own, the two rules, the consumer's, and the admin programs;
  499 with what the pre-reviews of all phases led to.
