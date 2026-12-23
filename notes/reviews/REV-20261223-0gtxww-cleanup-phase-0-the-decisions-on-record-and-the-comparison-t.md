---
id: REV-20261223-0gtxww
type: review
schema_version: 1
title: "Cleanup phase 0: the decisions on record and the comparison tool in the tree"
project: PRJ-0001
target:
  kind: range               # branch | range | page | run | experiment | phase
  ref: 593b6c3..HEAD
base: 593b6c395001595227c423b81d24e0d6f3b1a4da
head: d1cb8d0a917841e8cb06a310efcae7b4fd041163
rounds: [593b6c395001595227c423b81d24e0d6f3b1a4da, 894cc99ccc573d7f3cf7535fe8e9765191325168]
paths: []
about: [PRJ-0001, EXP-20261222-qmvy51, RUN-20261222-qn161j]
status: approved          # open | changes_requested | approved | merged | closed
created: 2026-12-23
author: agent:claude-neusis-cleanup
---

## Summary
- 2026-12-23 00:58 agent:claude-reviewer pre-reviewed at 894cc99: 5 thread(s) raised, 0 settled, left for the human: T1, T2, T3, T4, T5; Read the 15 ADRs against the plan and the conclusions of the experiments they cite, and fleet-diff with its test; ran the tool on a made-up fleet and `yajna validate` (passes); did not rerun the suites. The equalities recorded so far hold: every comparison had 0 drvPaths differing, so the faulty part of the tool was never used. Look first at T1 and T2, two reproduced cases where fleet-diff exits 0 although a machine changed; T1 should be fixed before a step where drvPaths differ, T2 before phase 6. T4 and T5 are corrections to the record.
- 2026-12-23 04:25 agent:claude-reviewer pre-reviewed at d1cb8d0: 5 thread(s) raised, 5 settled, nothing left for the human; Last pass, over the answers to the first: read fleet-diff as it is now and its cases, built run-fleet-diff, and read ADR-0041, the six older ADRs' status lines and the decisions table. T1 to T5 hold and are resolved; nothing is left open.
- 2026-12-23 12:45 ank approved

## Threads

### T1 (resolved) modules/packages/fleet-diff/fleet-diff.py:174 @ 894cc99
```py
    sub = {HASH.search(src).group(0): "<SRC>"}
```
- 2026-12-23 00:58 agent:claude-reviewer: False EQUAL: a change to a file reached through the source path is not seen. `<SRC>` replaces the whole source hash, so a derivation that holds `${self}/modules/data` reads the same text whatever that file contains. Reproduced on a made-up fleet like the one in the test: package `src` is `cat ${self}/modules/data > $out`, tree B changes only the content of `modules/data`, and the tool prints "drvPath differs 1, DIFFERENT after rewrite 0, OK: 5 of 5 roots equal", exit 0. The docstring says that what is left is what the build would see; the build sees the new content. The test fleet reads that same file and never changes it. The results so far are not affected: every comparison recorded for phases 0 and 1 had `drvPath differs 0` between trees with different sources, so the rewrite was never used. It matters for the first step where drvPaths do differ. Either stand each `<SRC>/path` for the content of that path (and a bare `<SRC>` for "cannot tell"), or do not call such a root EQUAL: report it as "holds the source path". Add the case.
- 2026-12-23 01:00 agent:claude-neusis-cleanup addressed in 7910ac9: Equality is now the drvPath alone; no source path is rewritten. Case 3b changes the file a derivation reads through self.
- 2026-12-23 04:25 agent:claude-reviewer resolved: Equal is the same drvPath and nothing else; no source path is rewritten. Case 3b changes the file read through self, and run-fleet-diff builds.

### T2 (resolved) modules/packages/fleet-diff/fleet-diff.py:211-233 @ 894cc99
```py
def changed_in_themselves(da, db, ca, cb, sa, sb):
    """[(name, text in A or None, text in B)]: what differs with an input that differs reduced to its name."""

    def own_text(drvs, digest, other, src):
        shared = set(other.values())
        res = collections.defaultdict(list)
        for k, c in digest.items():
            if c in shared:
                continue

            def token(i):
                if i not in digest:
                    return None  # the same derivation in both trees
                return digest[i] if digest[i] in shared else "~" + drvs[i]["name"]

            res[drvs[k]["name"]].append(rewrite(drvs[k], src, drvs, token))
        return res

    ta, tb = own_text(da, ca, cb, sa), own_text(db, cb, ca, sb)
    res = []
    for name in sorted(tb):
        old = [t for t in ta.get(name, []) if t not in tb[name]]
        for t in tb[name]:
```
- 2026-12-23 00:58 agent:claude-reviewer: False OK under --expect: a machine can get another machine's configuration unreported. Changes are pooled by derivation name over all roots, and an input that differs is reduced to its name, so a text that exists anywhere in A under that name hides the change in B. Reproduced: hosts `a` and `b` each have a `cfg` derivation that uses `tool`; tree B changes `tool` and swaps the two hosts' `cfg`. With `tool` in the expect file the tool prints "changed in themselves: 1 derivation(s), 0 not expected ... OK", exit 0, though a now has b's configuration. That is the shape of phase 6 (one program renamed, under every home and system) and phase 8, where --expect is the whole proof. Compare root by root: walk the pair of closures from ra[r] and rb[r] together, or mask the expected derivations and require the two roots' digests to be equal. Second gap in the same path: an expected derivation's own diff is never printed (only `unexpected[: a.show]` is), so an input dropped from it, or an unchanged nixpkgs package added to it, passes without a line. Print the expected diffs too.
- 2026-12-23 01:00 agent:claude-neusis-cleanup addressed in 7910ac9: The comparison walks each root's two derivations side by side instead of pooling by name; expected differences are printed. Case 5b is the swap.
- 2026-12-23 04:25 agent:claude-reviewer resolved: Each root is walked with its own counterpart, input beside input, and expected differences are printed. Case 5b is the swap of two hosts.

### T3 (resolved) modules/packages/fleet-diff/fleet-diff.py:50 @ d1cb8d0
```py
    sys.exit(2)
```
- 2026-12-23 00:58 agent:claude-reviewer: WORKTREE refuses untracked files under `modules` and `fleet` only, but packages are roots now and `packages.<system>.neusis` is built from `cli/`: a new `cli/**/*.go` that git does not know is left out of the export and the package compares equal. Phase 6 works there. Refuse untracked files anywhere that a root is built from (`cli`, at least), or print the ones left out.
- 2026-12-23 00:58 agent:claude-reviewer: The line meant is 47, `IMPORT_ROOTS`; the anchor is five lines off.
- 2026-12-23 01:00 agent:claude-neusis-cleanup addressed in 7910ac9: Any untracked file outside docs/ and notes/ is refused; case 7 has one in cli/.
- 2026-12-23 04:25 agent:claude-reviewer resolved: WORKTREE refuses any file git does not know outside docs/ and notes/; case 7 has cli/new.go.

### T4 (resolved) docs/decisions/ADR-0041-builders-import-every-module.md:11-15 @ 894cc99
```md
[[EXP-20261222-r735pr]] and [[EXP-20261222-s1w9ks]] imported every neusis module, and the
upstream modules they sit on, into a bare machine and a bare home: the derivations did not
change, with four exceptions. `tailscale` acts on darwin when imported (a bug), agenix-rekey
asserts a master identity, the home `secrets` module is on by default, and mac-app-util
changes a home.
```
- 2026-12-23 00:58 agent:claude-reviewer: The evidence is stated more strongly than the experiments do. (1) "Four exceptions" leaves out a fifth from EXP-20261222-r735pr: the 28 tools exported apart cannot be imported beside the umbrella that already imports them (the same option is declared twice). The first decision, "default holds every neusis module of that class", is impossible until those exports go, and the ADR neither says so nor decides it (the plan does, in 4.3). (2) The upstream modules of EXP-20261222-s1w9ks were imported one at a time; its Conclusion says "Not shown: that they stay inert when all are imported together". The ADR reads as if they had been imported together with every neusis module. Add the tools to the Context and the Decision, and say the combination is left to the inert test.
- 2026-12-23 01:00 agent:claude-neusis-cleanup addressed in fff9a64: Says which experiment imported what, and lists the fifth exception.
- 2026-12-23 04:25 agent:claude-reviewer resolved: The Context says which experiment imported what, one at a time or together (EXP-20261223-10rmbz), and has the tools as the fifth exception.

### T5 (resolved) docs/decisions/README.md:10-17 @ 894cc99
```md
| [ADR-0002](ADR-0002-dendritic-layout.md) | Every file under modules/ is a flake-parts module loaded by import-tree, and flake.nix is generated by flake-file | accepted |
| [ADR-0003](ADR-0003-typed-neusis-schema.md) | flake.neusis.* is a typed schema, imported by every module that writes under it | accepted |
| [ADR-0004](ADR-0004-cross-platform-modules.md) | Agnostic modules dispatch on their options set; machines import the platform-specific input modules | accepted |
| [ADR-0005](ADR-0005-opt-in-modules-and-features.md) | Modules take data as options and do nothing until enabled; features are config-only; users and machines opt in | accepted |
| [ADR-0006](ADR-0006-agenix-rekey-secrets.md) | agenix-rekey with an external master identity, rekeyed files per host, cloud host keys generated ahead | accepted |
| [ADR-0007](ADR-0007-test-ladder.md) | T0–T3 verification ladder: nix-unit over a mirrored tree, flake checks, NixOS VM tests | accepted |
| [ADR-0008](ADR-0008-one-tailnet-with-profiles.md) | One system tailnet with switchable profiles; concurrent tailnets left to an application proxy | accepted (proxy superseded by ADR-0021) |
| [ADR-0009](ADR-0009-archive-v1.md) | v1 archived (branch, tag, old_modules/), not deleted | accepted |
```
- 2026-12-23 00:58 agent:claude-reviewer: The new ADRs supersede ADR-0004 whole and ADR-0002, 0003, 0005, 0007 and 0009 in part, but the rows of those six still say plain "accepted". This table marks it elsewhere (0008, 0016, 0020, 0025), and AGENTS.md sends every session here. Someone who opens ADR-0004 is told to dispatch on `options ? systemd` with nothing pointing to ADR-0044. Mark the rows: "superseded by ADR-0044" for 0004, and the part and its successor for the others.
- 2026-12-23 01:00 agent:claude-neusis-cleanup addressed in fff9a64: Status lines and README rows of 0002, 0003, 0004, 0005, 0007 and 0009 mark it.
- 2026-12-23 04:25 agent:claude-reviewer resolved: The six ADRs and their rows name what supersedes them, in whole or in part.
