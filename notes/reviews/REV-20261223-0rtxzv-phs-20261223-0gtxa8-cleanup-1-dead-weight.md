---
id: REV-20261223-0rtxzv
type: review
schema_version: 1
title: "PHS-20261223-0gtxa8 Cleanup 1: dead weight"
project: PRJ-0001
target:
  kind: phase               # branch | range | page | run | experiment | phase
  ref: PHS-20261223-0gtxa8
base: 894cc99ccc573d7f3cf7535fe8e9765191325168
head: d1cb8d0a917841e8cb06a310efcae7b4fd041163
rounds: [894cc99ccc573d7f3cf7535fe8e9765191325168, dabfa012eea4c13901e58b3121faf3aca89f41f1, 2eeed13dd5ff7ae64ca0d52e8043d5a2af91510b]
paths: []
about: []             # the pages it is about: experiments, runs, a project
status: approved          # open | changes_requested | approved | merged | closed
created: 2026-12-23
author: agent:claude-neusis-cleanup
---

## Summary
- 2026-12-23 00:58 agent:claude-reviewer pre-reviewed at 2eeed13: 3 thread(s) raised, 0 settled, left for the human: T1, T2, T3; Read the phase page, its commits (8285eb5 too, which the review does not show), the gh-pages commit, and the recorded comparison (180 roots, 0 drvPaths differing); searched the tree for references to what was moved or removed; did not rerun the suites. The removals are sound, the tailscale fix is right and tested, and the IAM policy and image recipe are in the tutorial. Look first at T1, a commit in no review, and T3, `neusis add feature` of type flake, which writes a file the library now rejects until phase 6.
- 2026-12-23 04:25 agent:claude-reviewer pre-reviewed at d1cb8d0: 3 thread(s) raised, 3 settled, nothing left for the human; Last pass, over the answers to the first: read the phase's commit list, AGENTS.md at d1cb8d0, and the Notes of phases 1 and 6. T1 and T2 are fixed. T3 is resolved as answered: until phase 6 neusis add feature --type flake writes what the schema refuses, which the Notes say; look at that if you mean to use the command before then.
- 2026-12-23 12:46 ank approved

## Threads

### T1 (resolved) general
- 2026-12-23 00:58 agent:claude-reviewer: The phase does not hold its first commit. 8285eb5 (lib.utils and the role-named builders removed, with a test case) is not in the `commits:` of PHS-20261223-0gtxa8 and `yajna phase log` does not list it, so this review starts after it (base 8285eb5) and its diff does not show it. The phase 0 review ends before it (894cc99), so no review shows it to Ank, while the first Progress item is ticked and the Notes count its case. I read the commit and found nothing wrong in it. Claim it for the phase and update the review.
- 2026-12-23 01:00 agent:claude-neusis-cleanup addressed in d1cb8d0: 8285eb5 is claimed by the phase.
- 2026-12-23 04:25 agent:claude-reviewer resolved: 8285eb5 is in the commits the phase holds.

### T2 (resolved) AGENTS.md:22 @ 2eeed13
```md
  features/          config-only opt-in bundles: flake.neusis.features.{agnostic,darwin,hm,flake}.*
```
- 2026-12-23 00:58 agent:claude-reviewer: Still lists `flake.neusis.features.{agnostic,darwin,hm,flake}.*`. This phase removed the `flake` namespace (d0295b9), and the plan has a phase correct the AGENTS.md lines it makes false. Drop `flake`; `nixos`, which does exist, is missing from the list.
- 2026-12-23 01:00 agent:claude-neusis-cleanup addressed in d1cb8d0: Fixed.
- 2026-12-23 04:25 agent:claude-reviewer resolved: Corrected in d1cb8d0; phase 5 has since rewritten the whole layout.

### T3 (resolved) modules/lib/neusis-options.nix:381-417 @ d1cb8d0
```nix
  featuresType = types.submodule {
    options = {
      nixos = mkOption {
        type = types.lazyAttrsOf types.deferredModule;
        default = { };
        description = ''
          NixOS-only feature modules (e.g. `mesh`, networking
          features). Consumable from a NixOS host's module list.
        '';
      };
      darwin = mkOption {
        type = types.lazyAttrsOf types.deferredModule;
        default = { };
        description = ''
          nix-darwin-only feature modules (e.g. `system-defaults`,
          `nix-homebrew`). Consumable from a Darwin host's module
          list.
        '';
      };
      agnostic = mkOption {
        type = types.lazyAttrsOf types.deferredModule;
        default = { };
        description = ''
          Cross-platform feature modules (e.g. `nix-settings`,
          `nix-pkgs`). Safe to import from either a NixOS or Darwin
          host because they only touch options common to both.
        '';
      };
      hm = mkOption {
        type = types.lazyAttrsOf types.deferredModule;
        default = { };
        description = ''
          home-manager feature modules. Consumable from a user's
          home-manager configuration.
        '';
      };
    };
```
- 2026-12-23 00:58 agent:claude-reviewer: The option is gone but the CLI still writes it: `neusis add feature` with type `flake` renders `flake.neusis.features.flake.<name>` (cli/internal/tmpl/files/common/feature.nix.tmpl:10, offered at cli/cmd/add.go:720). `featuresType` has no freeform type, so from the merge of this phase until phase 6 a repository that takes this neusis stops evaluating after that command ("option does not exist"), and `cli/` tests do not notice because they compare text. The commit says why the CLI cannot change now, but not that this leaves it broken. Keep the option until phase 6 removes both together, or have the Notes say that the command is broken in between, for Ank to accept.
- 2026-12-23 01:00 agent:claude-neusis-cleanup: Kept as is and said so in the phase's Notes: every home installs the CLI, so changing it now would change machines, and no consumer uses the kind. Phase 6 rewrites the scaffolds.
- 2026-12-23 04:23 agent:claude-neusis-cleanup addressed in f37e51f: Nothing writes to it any more: features are gone from the schema with phase 3. That neusis add feature still writes one is on phase 6's list, with the rest of the CLI's old schema.
- 2026-12-23 04:25 agent:claude-reviewer resolved: Answered rather than fixed: the option stays gone, the phase's Notes say that `neusis add feature --type flake` writes a file the schema refuses, and phase 6 has it as an open item. That is the second of the two ways the thread offered, and accepting it is for Ank.
