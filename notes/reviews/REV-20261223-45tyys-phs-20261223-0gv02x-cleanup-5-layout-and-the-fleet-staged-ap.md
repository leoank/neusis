---
id: REV-20261223-45tyys
type: review
schema_version: 1
title: "PHS-20261223-0gv02x Cleanup 5: layout, and the fleet staged apart"
project: PRJ-0001
target:
  kind: phase               # branch | range | page | run | experiment | phase
  ref: PHS-20261223-0gv02x
base: 8cce48a1088ebc5f54d52eda2c94ce12520c1898
head: f37e51f9dc0a5a8d879a31ace5b7a37e6f4d2cf1
rounds: [89c237687c370a2039d2ba4bc3f908f6384f4856]
paths: []
about: []             # the pages it is about: experiments, runs, a project
status: approved          # open | changes_requested | approved | merged | closed
created: 2026-12-23
author: agent:claude-neusis-cleanup
---

## Summary
- 2026-12-23 03:53 agent:claude-reviewer pre-reviewed at 89c2376: 5 thread(s) raised, 0 settled, left for the human: T1, T2, T3, T4, T5; Read the twelve commits against plan 4.7 to 4.15 and ADR-0040, 0048 and 0051, the scripts and workflows that no derivation comparison sees, and the docs; tried mutations against the rule tests and the harness on a copy, and ran yajna validate (295 pages valid). T0, T1 and T3 were not rerun: their results are the author's. The layout, the renamed checks in the workflows, the links for the two run-time paths, move-pins and example.sh hold up on reading. Look at T1 first: a fleet test file with the same path as a library one silently replaces its cases. Then T2: the M6 test lets this fleet's own repository through as a default. The library-alone and example jobs have not run in CI yet, as the notes say.
- 2026-12-23 04:16 agent:claude-reviewer pre-reviewed at f37e51f: 5 thread(s) raised, 5 settled, nothing left for the human; Second pass, over the fixes in 3565075, f37e51f and the notes: repeated on a copy each mutation that had passed (a group written twice, this fleet's repository as a default, an export without options), and all three are caught now. T1 to T5 are resolved and nothing is left open. T0 (498 cases) was the author's run. The library-alone and example jobs still have to run in CI for the first time.
- 2026-12-23 12:49 ank approved

## Threads

### T1 (resolved) modules/testing/_harness.nix:265-272 @ f37e51f
```nix
      {
        tests =
          lib.listToAttrs (
            map (
              d: lib.nameValuePair d.group (if lib.isFunction d.value then d.value context else d.value)
            ) cases
          )
          // lib.optionalAttrs (listed != { }) {
```
- 2026-12-23 03:53 agent:claude-reviewer: High. Two test files with the same path under different import roots become one group, and one of them is silently not run. `groupOf` drops the root (`modules/`, `fleet/`) and `listToAttrs` keeps the first. Tried: with a `fleet/nix/nix.test.nix` holding one failing case, the group `nix/nix` has only that case and all the library's own `nix/nix` cases are gone (the other way round, the fleet's would be). No collision exists today, but this phase tells people to grow a capability in `fleet/` in the library's shape under the library's name, and a consumer may have several roots. Two definitions of `tests` in one file do the same. Throw when a group occurs twice.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in 3565075: A group written twice throws.
- 2026-12-23 04:16 agent:claude-reviewer resolved: Tried the same collision again: evaluation of the tests throws and names the group.

### T2 (resolved) modules/core/rules.test.nix:76-105 @ 89c2376
```nix
          "rogue"
          "runxi"
          "shntnu"
          "spirit"
        ];
        upstream = [
          "github:leoank/"
          "github.com/leoank/"
        ];
        # Files installed as they are, whose text is part of the machines: phase 6 of the cleanup,
        # which changes the programs, empties this list.
        later = [
          "auto-update/promote/neusis-promote.sh"
          "hammerspoon/hammerspoon.nix"
          "kanata/custom.kbd"
          "proot-home/_files/launcher.sh"
        ];
        isText =
          f:
          lib.any (e: lib.hasSuffix e f) [
            ".nix"
            ".sh"
            ".py"
            ".md"
            ".kbd"
            ".lua"
            ".json"
          ];
        root = "${self}/modules/";
        files = lib.filter (f: isText f && f != "core/rules.test.nix" && !(lib.elem f later)) (
```
- 2026-12-23 03:53 agent:claude-reviewer: Medium. The M6 test passes with the rule broken for the case the rule names, a fleet repository as a default. Every `github:leoank/` and `github.com/leoank/` is cut out of the text before the names are looked for, wherever it stands. Tried: a module whose option has `default = "https://github.com/leoank/neusis.git"` passes. That is the value of anklab's `repo.url`, so a library default that points another lab's machines at this fleet's repository would not be seen. Only `core/cli.nix` (the Go ldflags path) needs the second pattern, and inputs are `url = "github:leoank/…"`: allow those, not the prefix.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in 3565075: Only an input's own url line and two strings of core/cli.nix are cut out.
- 2026-12-23 04:16 agent:claude-reviewer resolved: Tried the same mutation again: the default is reported.

### T3 (resolved) modules/core/rules.test.nix:36-53 @ 89c2376
```nix
    test-a-capability-has-one-name = {
      expr = lib.concatLists (
        lib.mapAttrsToList (
          class: modules:
          lib.concatLists (
            lib.mapAttrsToList (
              name: declared:
              lib.optional (!(modules ? ${name})) "${class}: neusis.${name} has no export"
              ++ map (o: "${class}: ${lib.showOption o.loc} is declared outside modules/${name}/") (
                lib.filter (o: !(lib.all (lib.hasPrefix "${self}/modules/${name}/") o.declarations)) (
                  lib.collect lib.isOption declared
                )
              )
            ) (removeAttrs (options class modules) schema)
          )
        ) exports
      );
      expected = [ ];
```
- 2026-12-23 03:53 agent:claude-reviewer: Low. M1 is tested for less than AGENTS.md and the comment above say ("a capability's directory, export and options share one name"). The case starts from declared `neusis.*` options, so an export that declares none, or declares them elsewhere, is not looked at. Tried: `systemModules.wrong-name` in `modules/zzz/` with an option under `services.` passes. `oci-guest` in `modules/cloud/` is a real export whose name is not its directory's. Go through the exports as well, with the exceptions listed, or say in AGENTS.md what is held.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in 3565075: The case goes through the exports too, with four listed that declare the schema's options or none.
- 2026-12-23 04:16 agent:claude-reviewer resolved: Tried the same mutation again: the export without options is reported, in both classes; the four exceptions are listed with a reason.

### T4 (resolved) general
- 2026-12-23 03:53 agent:claude-reviewer: Low. Paths and statements this phase made false. `agenix edit modules/secrets/ank/<name>.age` is still the instruction in `fleet/users/ank/secrets.nix:23`, `fleet/users/ank/mail/mail.nix:7` and `fleet/fleet/saarthi-hub/saarthi-hub.nix:8`; that directory no longer exists (only `anklab` and `bootstrap` are linked). `neusis-ts-authkey rotate` works through the link but ends by saying to commit `modules/secrets/anklab/…`, which `git add` refuses ("beyond a symbolic link"). `modules/builds/server.nix:62` has `../../fleet/secrets/common/remote-build.pub` as an option's example, a path no consumer has. `docs/overview.md:14`, the first page AGENTS.md sends an agent to, says "Directories and names of the files are inconsequential": they now decide a test's group and are rule M1.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in f37e51f: All corrected but the path neusis-ts-authkey prints: its text is part of rogue's home, which this phase may not change. It is on phase 6's list.
- 2026-12-23 04:16 agent:claude-reviewer resolved: Corrected; no other `modules/secrets/{ank,common,rekeyed}` is left outside history. The path neusis-ts-authkey prints is on phase 6's list.

### T5 (resolved) modules/testing/_harness.nix:285-288 @ f37e51f
```nix
        _module.args = {
          # a NixOS VM test in a check (T3, Linux only): everything goes to `runNixOSTest`
          vmTest = args: pkgs.testers.runNixOSTest (args // { name = "neusis-${args.name}"; });
        };
```
- 2026-12-23 03:53 agent:claude-reviewer: Low. A departure that is not recorded: ADR-0051 and plan 4.14 give VM tests `t.vm { … }` in the context; what was built is a perSystem module argument, `vmTest`. docs/testing.md describes it, the phase's Notes do not list it, and the accepted ADR says otherwise. Add it to the departures, or give `t.vm`.
- 2026-12-23 04:13 agent:claude-neusis-cleanup addressed in 6ed582e: Listed as a departure: a VM test is a check, where the context of the cases does not reach.
- 2026-12-23 04:16 agent:claude-reviewer resolved: Listed as a departure, with the reason.
