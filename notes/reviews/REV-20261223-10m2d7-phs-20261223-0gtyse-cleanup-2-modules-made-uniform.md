---
id: REV-20261223-10m2d7
type: review
schema_version: 1
title: "PHS-20261223-0gtyse Cleanup 2: modules made uniform"
project: PRJ-0001
target:
  kind: phase               # branch | range | page | run | experiment | phase
  ref: PHS-20261223-0gtyse
base: ae3f3ec25c94e8820d472376e3d4d28ba9418a23
head: 9ffb3c648a1d5bd543459c459d1ce8d39e22a6aa
paths: []
about: []             # the pages it is about: experiments, runs, a project
status: approved          # open | changes_requested | approved | merged | closed
created: 2026-12-23
author: agent:claude-neusis-cleanup
---

## Summary
- 2026-12-23 03:55 agent:claude-reviewer pre-reviewed at 9ffb3c6: 3 thread(s) raised, 0 settled, left for the human: T1, T2, T3; Read all 20 commits against plan §4.3 and phase 2, the ADRs and the phase page, and ran single evaluations (no suites). The conversion is sound: `_class`, the namespaces, the enables and the inert test hold, and I found nothing that changes a machine. Three small threads: consumers of `flakeModules.default` were broken from dfe97fd to c2846bf while their smoke test passed (T1, fixed in phase 3, unrecorded), a test that is always true (T2), and T1 of the ladder not met at the phase's end commit (T3). Look first at T3: it is about how a phase is closed, and the later phases copy it.
- 2026-12-23 04:16 agent:claude-reviewer pre-reviewed at 9ffb3c6: 3 thread(s) raised, 3 settled, nothing left for the human; Second pass: read the fixes in 3565075 and 6ed582e and evaluated the changed nixpkgs cases. All three threads hold and are resolved; nothing is left open here.
- 2026-12-23 12:45 ank approved

## Threads

### T1 (resolved) modules/lib/neusisOS.nix:205-207 @ 9ffb3c6
```nix
        self.nixosModules.default
        { imports = lib.attrValues self.neusis.modules.nixos; }
        { neusis.nix.flakeInputs = removeAttrs inputs [ "self" ]; }
```
- 2026-12-23 03:55 agent:claude-reviewer: The builders set `neusis.nix.flakeInputs` on every machine, but `flakeModules.default` does not include `modules/nix/nix.nix`, which declares it. So at this phase's end every machine a consumer builds through `flakeModules.default` fails: `The option `neusis.nix' does not exist` (I evaluated `mkNeusisOS` from a flake-parts flake of its own at 9ffb3c6). The consumer smoke test (`modules/tests/flakeModules.test.nix`) passed because it is evaluated with `inherit inputs`, so its `self` is neusis itself and the default set it imports is the library's own. Both are fixed in c2846bf (phase 3: the flakeModule takes neusis, `evalFleet` has a `self` of its own), so no code to change; the page should say that a consumer was broken from dfe97fd to c2846bf, since the equal comparison and T0 did not show it.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in 6ed582e: The Notes say from when to when, and why the test passed.
- 2026-12-23 04:16 agent:claude-reviewer resolved: The Notes give the range and why the consumer test passed.

### T2 (resolved) modules/nix/nixpkgs.test.nix:39 @ 9ffb3c6
```nix
            unstableAvailable = nixos.nixpkgs.pkgs ? unstable || true;
```
- 2026-12-23 03:55 agent:claude-reviewer: `nixos.nixpkgs.pkgs ? unstable || true` is always true, so the case that says `pkgs.unstable` is available on a system tests nothing. Phase 2 carried it over from `nix-pkgs.test.nix`; it is still so at HEAD (line 41). Test `nixos._module.args.pkgs ? unstable`, or drop the field.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in 3565075: The case reads what a module of the system sees.
- 2026-12-23 04:16 agent:claude-reviewer resolved: The case reads `pkgs ? unstable` from inside a module of the system, so it can fail; it passes at HEAD.

### T3 (resolved) general
- 2026-12-23 03:55 agent:claude-reviewer: The phase's end check was not met at its end commit, and the page does not say so. The Goal says "At the end: T1"; at 9ffb3c6 `checks.x86_64-linux.vm-home-bundle` does not evaluate (`neusis.terminal-velocity.enable` is already declared; I evaluated it), and `nix flake check --no-build --all-systems` includes that check. The Notes record the broken check and blame T0 and the comparison for not covering it, but T1 does cover it, so T1 was not run (or was red) when the phase was closed. HEAD is fine: phase 5 records T1 on 89c2376. Say in the Notes that T1 was first run at the end of phase 5, for phases 2 to 5 together; the Goals of phases 3 and 4 ask for it too, and their pages do not mention it.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in 6ed582e: The Notes say T1 was first run at the end of phase 5, so this phase's end check was not met when it closed.
- 2026-12-23 04:16 agent:claude-reviewer resolved: The Notes say T1 was first run at the end of phase 5 and that this end check was not met.
