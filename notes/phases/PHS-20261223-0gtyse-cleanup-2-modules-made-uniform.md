---
id: PHS-20261223-0gtyse
type: phase
schema_version: 1
title: "Cleanup 2: modules made uniform"
project: PRJ-0001
status: done
since: ae3f3ec25c94e8820d472376e3d4d28ba9418a23
until: 9ffb3c648a1d5bd543459c459d1ce8d39e22a6aa
commits: [1ed78c183428f92dff2609d69aa59c9eac0ba1a0, 72d00c76af97fa7e2a56acba08488b4e4b9a5a1a, 9558a039d66af06f37e23273274f7026120889ae, 86b6a3e8ad26aada5703d7ed738a0125c8e9a9e0, 26b537c0ebbb90bf55d57d18dadc56e4eeb97da0, 5925301ca35a4edf42fb5f0850ce8322d3fde0bb, 429d4328d670f95dd9d3ff407cfaf61938e1f0d8, 970f957a79d4be8a034a69355cfbf8599ac559d7, be01806e40cdaae15d0380396d4292b15984200b, b9d7f740d1d5c68b27ea358f78fc0d8565fa27f6, b1af4f0f0c90c973ccdd0fb23d01068abcd5df7a, f84f954ac6e1ad8c2bd9f2b2bdf8b8c8adb8039d, dfe97fdfd6dc5beffa03cd6611cfd3c74851ccc7, 3f9192acadb7a8535bcbd025ffd684fce509987a, b9dc0549c8f167f8a9c985a85f39d544e9f171a7, e051aeb7c39d675a5d71a4e2de0bdad95dae31f8, a6465be76b76ed680ac0329f4d4dc462fcbc87e9, 4bd4b08bb7cdb72510e8c130ae91784e1b3edae5, d7c56da7ea619831b71826e4cc3770c9d8987802, 9ffb3c648a1d5bd543459c459d1ce8d39e22a6aa]
created: 2026-12-23
author: agent:claude-neusis-cleanup
tags: []
---

## Goal
Rules M1 to M5 of `docs/cleanup-plan.md` §4.3 hold, and machine files hold no neusis imports. Plan §5, phase 2; ADR-0041, 0044, 0045, 0047, 0048.
Check after every commit: `fleet-diff` equal, T0. At the end: T1, and the inert test for all three classes.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] Experiment: do the upstream modules stay inert when all are imported together, beside the neusis modules that configure them (plan §6)
- [x] System modules on `_class`, importing their upstream module, under `neusis.<capability>`
- [x] Generic features are modules with an `enable`; the font, the keyboard remap and the darwin aggregator are lines in rogue's file
- [x] Fleet-only features are modules with an `enable`, listed in `flake.neusis.modules`; the metrics features join the library
- [x] Home modules: `secrets` has an `enable`, the shared option declarations are merged, the umbrellas import their tools from files
- [x] `<class>Modules.default`, the inert test, and the builders importing both
- [x] No `inputs` or `outputs` specialArgs

## Notes
- Departures from the plan:
  - `flake.neusis.modules.<class>` is an attrset by name, not a list, so a test or a consumer can
    name one, and a module written twice fails.
  - `oci-guest` has no `enable`. nixpkgs' OCI profile acts as soon as it is imported, and an import
    cannot depend on an option. It stays a module a machine imports by name, outside the default
    set. `mac-app-util` and `secrets` are by name for the same reason: agenix-rekey asserts a
    master identity once loaded, and `agenix rekey` takes every home that has `age`.
  - Reordered lists. Importing every module changes the order in which modules add packages to
    `systemPackages` and `home.packages`. Ank chose (2026-12-23) to accept a reorder that is shown
    to change nothing: `fleet-diff --allow-reorder` takes the same elements in another order only
    where no two of the reordered packages supply the same file, prints each, and fails otherwise.
    ADR-0046 has the rule.
- The experiment ([[EXP-20261223-10rmbz]]): all modules of a class imported together are inert, for
  NixOS, darwin and homes on both platforms.
- Closures: `inputs` includes `self`, so `neusis.nix.flakeInputs` leaves it out.
- vmagent's flags are positional for its remote writes; the forward to Grafana Cloud needed
  `mkBefore` to keep the order. The comparison found it.
- The check of a commit (T0 and the comparison of systems, homes and packages) does not include
  the VM tests. `checks.*.vm-home-bundle` did not evaluate from 4bd4b08 to e6f3f52: the test still
  imported three home modules by name beside the default set. c2846bf, in phase 3, fixed it.
  T1 does include it: it was not run at this phase's end but first at the end of phase 5, for
  phases 2 to 5 together, so this phase's end check was not met when it closed.
- A consumer of `flakeModules.default` was broken from dfe97fd to c2846bf: the builders set
  `neusis.nix.flakeInputs`, and the default set they imported was the consumer's own, without
  the module that declares it. The consumer test passed, because its `self` was neusis.
- A home module imported by name beside the default set declares its options twice, which is an
  error. System modules carry a key and count once; `homeModules` is home-manager's option, which
  adds none. The tutorials say to enable, not import.
- Cases: 470 to 473. New: the inert case per class and the one that sees a module that acts on
  import, that a module imported twice counts once, and that a module of the wrong class is
  refused. Gone with what they tested: the feature lists, the font and the key remap, and
  importing `secrets` as enabling it.
