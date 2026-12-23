---
id: REV-20261222-rg6ej3
type: review
schema_version: 1
title: "Critical review of neusis and the cleanup plan: library and fleet apart, labs own their resources, modules by capability"
project: PRJ-0001
target:
  kind: range               # branch | range | page | run | experiment | phase
  ref: 08d125e..HEAD
base: 08d125e5162c2344df20e438844d96320f44546a
head: cf708787350e573a6363740cd0502bf2ef715183
rounds: [08d125e5162c2344df20e438844d96320f44546a, 46500cdd3944f390c5ebf2fb3929caa62c7763d3, 0e740b7aad9d3112cb2489a028d2a122d73da740, c0d60878eaf59bbcf5d47d7ade070dca7a8e9571, 979adad315ea90d52a9a4781581f1b25dc43477f, 5c9ce30a56bfdd3b579a503df20aeb257fe69828]
paths: []
about: [PRJ-0001, EXP-20261222-qkqyyn, EXP-20261222-qmvy51, EXP-20261222-r735pr, EXP-20261222-s1w9ks, EXP-20261222-s1waj4, EXP-20261222-s1wat4, EXP-20261222-s1wb5g, EXP-20261222-s1wbqp, EXP-20261222-sxjjm0, EXP-20261222-szeftz, EXP-20261223-03nxx8]
status: approved          # open | changes_requested | approved | merged | closed
created: 2026-12-22
author: agent:claude
---

## Summary
- 2026-12-22 22:48 agent:claude-reviewer pre-reviewed at 46500cd: 11 thread(s) raised, 0 settled, left for the human: T1, T2, T3, T4, T5, T6, T7, T8, T9, T10, T11; Read docs/cleanup-plan.md in full, the three experiments with their runs, scripts and result.txt, the session page and the day's log, and the code the plan cites (machines, registries, features, the secrets, auto-update, home-update and tailscale modules, flakeModules.nix, the harness, the CLI readers, the workflows, gh-pages nav). Ran `yajna validate` (253 pages valid), reran RUN-20261222-qkxwx3 and RUN-20261222-r7351n into a scratch directory (both reproduce their result.txt; qn161j not rerun), and three eval-only probes of my own. The experiments claim what their runs show, except the remedies for the secrets modules in EXP-20261222-r735pr (T1, T2); the review's facts mostly hold (T10 lists the ones that do not). Read first: T1 (secrets cannot sit in the default sets as planned; shown by evaluation), T6 and T7 (the cutover: the recorded revision becomes the library's, and the switch check and the home follower cannot read a private repository), T4 (what cslab's and lmb's homes follow needs Ank's choice), then T3, T5 and T8 (phase 3 deletes `features/` before the fleet's features have a place; the comparison passes when a root disappears and never looks at the cloud stacks; the "fleet absent" check does not test that). T9 and T11 are gaps an implementer would stop on. Not raised as a thread: D1 to D12 are Ank's decisions with no ADR yet; the plan defers all ADRs to phase 0 on purpose.
- 2026-12-22 23:21 agent:claude-reviewer pre-reviewed at 0e740b7: 14 thread(s) raised, 11 settled, left for the human: T12, T13, T14; Second pass at 0e740b7. Read the second draft of docs/cleanup-plan.md in full, each fix against the text and the tree, the corrected Conclusion of EXP-20261222-r735pr, and the five new experiments with their runs, scripts and result.txt. Reran RUN-20261222-s1w92h, -s1waew, -s1wb8d and -s1wbbv into a scratch directory (all four reproduce their result.txt byte for byte; -s1wc7a and -qn161j not rerun), ran `yajna validate` (264 pages valid) and three more eval-only probes showing the default sets evaluate and stay inert without agenix. All eleven first-pass threads are resolved: the fixes hold. The five new conclusions claim what their runs show, bar one clause (T14). Read first: T12 (D19 needs a gate per group and lab-qualified group names in the promotion tool, and until the cutover an ungated home-only group would move the branch rogue follows), then T13 (the access example and the Cedar model name three real lab members, one as a closed account; Ank's call). T14 is four small corrections. The new sections (access 4.5, the lib 4.6, the CLI 4.10, phases 4 and 6) are otherwise in a workable order, and each rests on an experiment or on a check that can be run.
- 2026-12-23 00:05 agent:claude-reviewer pre-reviewed at 5c9ce30: 17 thread(s) raised, 14 settled, left for the human: T15, T16, T17; Third pass at 5c9ce30. Read the fixes for T12 to T14 and everything added since the second pass (D20 to D25, F16, 4.14, 4.15, flakeModules.testing, the new steps in phases 3, 5, 6, 8, 9 and 10, appendix rows) against modules/tests/harness.nix, the fixtures, the test files, tests.yml and kalam-zero-release.yml, the agent-harness guidelines file, AGENTS.md and neusis-promote; and the two new experiments with their runs, scripts and result.txt. Reran RUN-20261222-sxjk5j into a scratch directory (reproduces its result.txt; -szef7y, -s1wc7a and -qn161j not rerun), ran `yajna validate`, listed today's check names with `nix eval .#checks`, and tried a path as a nix-unit group name (it works). T12 to T14 are resolved; both new conclusions claim what their runs show; F16's facts hold. Read first: T15 (neusis's own AGENTS.md is corrected only in phase 10, while phases 2 to 6 make it tell agents to write the shapes and run the commands those phases removed), then T16 (4.15's move is checked by "every root equal", which holds only if the lock bump carries nothing else and the two repos' pins agree; no run shows it). T17 is three small points in the harness design. The order of the harness work across phases 3, 5 and 6 is doable and breaks neither the unchanged-machines rule nor the case count, apart from the `seededBuilders` point in T17.
- 2026-12-23 00:13 ank approved

## Threads

### T1 (resolved) docs/cleanup-plan.md:324-329 @ 46500cd
```md
- `nixosModules.default`, `darwinModules.default` and `homeModules.default` hold every
  neusis module of that class that passes the inert test. The builders import them (D7).
  A third-party module that acts on import (mac-app-util's) is wrapped in a neusis
  module that is not in `default` and is imported by name.
- agenix-rekey is imported by the builders when the lab declares `secrets`, and not
  otherwise, because it asserts on import (experiment 3).
```
- 2026-12-22 22:47 agent:claude-reviewer: The secrets modules cannot be both in the default sets and inert, and the plan's two remedies do not hold when evaluated. (1) System: with agenix imported, agenix-rekey not, and `self.nixosModules.secrets` imported but not enabled, the fixture fails: "The option `age.rekey' does not exist" (`config = mkIf cfg.enable { age.rekey = … }` in modules/agnosticModules/secrets.nix:76-83 names an option only agenix-rekey declares; mkIf does not hide that). So "agenix-rekey is imported by the builders when the lab declares secrets, and not otherwise" breaks every lab without secrets, including `examples/minimal`, once `secrets` is in `nixosModules.default`. RUN-20261222-r7351n never evaluated this: its reference set always had agenix-rekey with a master identity. (2) Home: modules/homeModules/secrets.nix:25-28 imports agenix-rekey's home module itself, and that module asserts on import (agenix + agenix-rekey home modules alone in `evalHm` fail with "age.rekey.masterIdentities or … must be set"). An "ordinary enable" (phase 2 step 3) therefore does not make it inert; the module's own comment at lines 33-38 says so. Both probes were run by the reviewer on the fixture at HEAD, eval only. (3) Ordering: the condition "the lab declares secrets" needs `labs.<lab>.secrets`, which is phase 3, while phase 2 step 4 and its check ("no machine file imports an upstream module a neusis module needs", inert test for three classes) already need the answer. The plan should say how secrets stays out of, or is made safe in, each default set (dispatch on `options.age ? rekey`; or the builders import the neusis secrets module together with agenix-rekey, by lab for systems and by what for a home?), and move that decision to where the data exists.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Section 4.3 now takes the secrets modules out of the default sets: agenix, agenix-rekey and the neusis secrets module travel as one 'secrets set', imported by name in phase 2 and added by the builders from phase 3 for a lab that declares secrets, with the lab's master identity. Phase 2 step 5 and phase 3 step 3 say so; phase 2 no longer depends on lab data.
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds. 4.3 takes the secrets set (agenix, agenix-rekey, the neusis secrets module) out of the default sets; phase 2 step 5 keeps it one import by name and phase 3 step 3 has the builders add it for a lab that declares secrets, so phase 2 no longer needs lab data. Checked by evaluation at HEAD: every system module but secrets with home-manager and comin and no agenix gives the bare fixture's drvPath on NixOS and on darwin (tailscale left out), and every home module but secrets and the 28 tools gives the bare home's, so the default sets stand without agenix.

### T2 (resolved) notes/experiments/EXP-20261222-r735pr-is-importing-every-neusis-module-and-the-upstream-modules-th.md#Conclusion @ 0e740b7
```md
## Conclusion
```
- 2026-12-22 22:47 agent:claude-reviewer: The Conclusion's remedies (2) and (3) are not carried by RUN-20261222-r7351n. The run shows agenix-rekey asserting on import and home `secrets` failing with agenix-rekey's assertion; it does not show that "home `secrets` gets an ordinary enable" makes it inert (it cannot: the home module imports agenix-rekey, which asserts whether or not neusis's option is set), nor that the system `secrets` module evaluates when agenix-rekey is left out (it does not: `age.rekey` is then undeclared). Details and the two probes are in T1. Also, for the record in the page's favour: "darwin: the same, except tailscale" was shown only one module at a time; the reviewer evaluated all darwin modules but tailscale together with the upstream set and got the bare fixture's drvPath (/nix/store/12fi3hzx…-darwin-system-26.11.3b80bdb.drv), so that claim holds.
- 2026-12-22 23:15 agent:claude addressed in f95a51f: The draft conclusion of EXP-20261222-r735pr no longer claims remedies (2) and (3): it now says the secrets modules cannot join the default set, cites your probes for why, and records your confirmation that the darwin modules but tailscale are inert together.
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds. The draft Conclusion (f95a51f) drops remedies (2) and (3), says the secrets modules stay outside the default set and why, and claims nothing beyond RUN-20261222-r7351n plus the probes it cites.

### T3 (resolved) docs/cleanup-plan.md:575-581 @ 46500cd
```md
3. Move each lab-wiring feature into defaults (table in 4.4), one capability per
   commit, deleting the feature and its imports. Move the secret paths they declared
   into the lab entry.
4. Flatten users: `bundles`, `homes`; roles by name.
5. Delete `registry/`, `features/`, `modules/deploy.nix`. Update the CI workflows and
   `lib.autoUpdate.ciMatrix` to iterate over labs instead of naming anklab. Update the
   CLI's schema extraction, `schema.json` and `doctor`.
```
- 2026-12-22 22:47 agent:claude-reviewer: Phase 3 deletes `features/` (and its goal is "no feature left") before the features that are neither generic presets (phase 2 step 2) nor lab wiring (phase 3 step 3) have anywhere to go. Appendix A sends `features/nixos/{saarthi-hub,nitya-server,nitya-token-probe,leoank-peer-relay}.nix` and sandhi's system features to `fleet/` in phase 4, `metrics-hub{,-grafana-cloud}` and `anvesana-monitor` to `modules/metrics/` in phases 4 and 5, and `features/flake/*` to `modules/flake/` in phase 4. ghost001 imports nine of these today (modules/machines/ghost001.nix). Between step 5 here and phase 4 step 2 they have no schema slot (`flake.neusis.features` is gone) and no directory, and `flake.neusis.modules.{nixos,darwin,home}` (4.5), the list that would carry them, is created by no step in any phase. The phase 3 check also greps for lab names "outside … the fleet-only modules", a location that does not exist until phase 4. Either phase 3 converts these into enable-gated modules on `flake.neusis.modules.*` (and says where the files sit meanwhile), or the deletion of `features/` moves to phase 4. Related: 4.7 puts "metrics wiring" in `fleet/` while appendix A puts all three metrics features in the library; say which part is which.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: The fleet-only features get a destination before features/ goes: phase 2 step 3 turns them into modules with an enable, listed in a new option flake.neusis.modules.{nixos,darwin,home} that the builders import; phase 3 step 5 deletes the features option and keeps those files; phase 5 moves them to fleet/. Appendix A's rows match.
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds. Phase 2 step 3 turns the fleet-only features into enable-gated modules on a new flake.neusis.modules option, step 5 has the builders import it, phase 3 step 5 keeps those files when the features option goes, and appendix A's rows agree. One leftover is in a new thread: phase 2 step 3 calls metrics-hub and anvesana-monitor fleet-only while appendix A sends them to the library.

### T4 (resolved) docs/cleanup-plan.md:415-418 @ 46500cd
```md
Lab membership: rogue, ghost001 and curiosity in anklab; oppy, spirit and karkinos in
cslab, `manage = "homes"`, with their builder entries; lgspark1, 3, 4 and 5 in lmb,
likewise. anklab's `builds.from` names all three, and the sparks keep
`clients = [ "rogue" ]`. cslab and lmb each get the deploy group their homes follow.
```
- 2026-12-22 22:47 agent:claude-reviewer: "cslab and lmb each get the deploy group their homes follow" cannot be implemented as written, and it changes how seven live homes are updated. Today those homes are in no deploy group: they follow anklab's `deploy/canary` directly, with anklab's signers (modules/users/ank/hosts/cslab.nix:53-58, lgspark.nix:148-150), so they receive exactly what rogue's gate passed. Under D5 their branch becomes `deploy/cslab/<group>` and `deploy/lmb/<group>` at cutover (phase 6 step 3), and the plan does not say: the groups' names; what moves those branches (a group's `after` names a group of the same lab, so "after anklab's canary" is not expressible in the 4.2 schema); whether CI gates them (`ciMatrix` throws for a member with no `nixos-`/`darwin-<host>` check, modules/lib/auto-update.nix:92-93, and home-only machines have none, so they must be `ci = false` or the function changes, which the phase 3 check "the same matrix … as before" has to allow for); and that phase 3 step 1 must also pin `branch = "deploy/canary"` on these two labs' groups, not only on anklab's, or the homes change. cslab and lmb also need their own copies of `signers`, `repo.url` and, for home secrets, ank's master identity under `secrets`, which is the repetition F3 objects to. This needs Ank's choice: one group per lab that is an alias of anklab's canary, own gated groups, or these homes keep following an anklab branch by explicit override.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Section 4.8 spells it out: cslab and lmb each get one canary group, after = null and ci = false, moving with every main that passes the shared tests; these homes no longer wait for rogue's gate; ciMatrix accepts a home-only machine in phase 3 step 2. Ank confirmed this on 2026-12-22 (D19).
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds as a decision. D19 and 4.8 name the group (canary per lab, after = null, ci = false), phase 3 step 1 pins both labs' groups to deploy/canary until cutover, and ciMatrix is changed in phase 3 step 2. What the decision needs from the promotion tool is not in any step; that is a new thread.

### T5 (resolved) docs/cleanup-plan.md:441-458 @ 46500cd
```md
**The derivation comparison.** `notes/runs/RUN-20261222-qn161j/oracle.py` exports two
trees (a commit, a directory, or the working tree), evaluates each as a `path:` flake,
instantiates every `nixosConfigurations.*`, `darwinConfigurations.*` and
`homeConfigurations.*`, and compares them. Equal `drvPath` means the same system. When
they differ it rewrites the differing derivations with source and output paths replaced
by tokens and prints where the difference starts. In phase 0 it becomes a package of
neusis (`nix run .#fleet-diff -- <base> WORKTREE`), so rebelfleet can run it too. Two
things to fix when promoting it: report a differing derivation that has a counterpart
of the same name before one that is new (the run reported the new `hello` tarball
rather than `system-path`), and add `--expect <file>`, a list of derivation names
allowed to differ, for the comparison across repositories.

Its limits, which the phases respect:

- The trees must be `path:` flakes. From a git checkout,
  `system.configurationRevision` differs by commit.
- It says nothing about a capability no machine uses. Those rest on their nix-unit
  tests, and the server capabilities of phase 5 on an example machine.
```
- 2026-12-22 22:47 agent:claude-reviewer: The proof tool can pass a step that lost something, in three ways the "limits" do not list and the two fixes for promotion do not cover. (1) A root that exists in only one tree is printed as "ONLY IN A" and the exit status stays 0 (oracle.py:181-201, 224: `differ` is computed over `both`). A builder rewrite in phase 3 that drops `home-ank@lgspark3`, or a root that fails to be listed, compares "equal". The check is worded "all roots equal"; the tool must fail on a missing or extra root unless `--expect` names it. (2) Only machines and homes are roots. Phases 3 and 4 also move `terranixModules/`, `modules/infra/` (four stacks with live state), `images/oci-base.nix`, `lib/cloud.nix` and every package, and nothing compares those until Ank's `plan -detailed-exitcode` in phase 6. Add the stacks' generated configurations and `packages.*` as roots (they are derivations too), or state that they are unchecked. (3) `WORKTREE` exports `git ls-files` only (oracle.py:49-56), and the implementer may not commit unasked, so a new file is silently absent unless `git add -N` was run; the plan's definition of "Compare" should say so. A fourth point is its own thread (T6): everything that depends on `self.rev` is null in both trees.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Section 4.11 lists the tool's fixes for phase 0: a root in only one tree is a failure unless --allow-missing names it; packages.<system>.* are compared by default (stacks, OCI image, kalam, CLI) and --checks adds every check; WORKTREE refuses when an untracked, unignored file is under an import root. Phase 0 step 2 adds a test with a root removed.
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds. 4.11 lists the fixes for phase 0: a root in only one tree fails unless --allow-missing names it, packages.<system>.* are roots by default and --checks adds the checks, WORKTREE refuses on an untracked file under an import root; phase 0 step 2 tests a tree with a root removed, and the rule in section 1 now covers packages.

### T6 (resolved) docs/cleanup-plan.md:339-351 @ 46500cd
```md
Capability modules use them for defaults, in the module's own file:

| Module | Defaults from the lab |
|--------|----------------------|
| `auto-update`, `home-update` | `url` from `repo.url`; `signers`; `branch` and `pollPeriod` from the host's deploy group; `notify` |
| `build-client`, `build-server` | the builder list; the key and its public half from `builds` |
| `secrets` (system and home) | `hostPubkey` from the host; `masterIdentities` and the storage directory from `secrets` |
| `tailscale` | a profile per `tailnets` entry, with its secrets declared; the default profile |
| accounts | roles from `users`; the initial password from `secrets` |

This is what replaces `anklab_mesh`, `ank_mesh`, `cslab_mesh`, `distributed-builds` and
the `auto-update` feature. A machine in a lab writes `neusis.tailscale.enable = true`.
It is also what makes them usable by a lab other than Ank's.
```
- 2026-12-22 22:47 agent:claude-reviewer: The plan does not say where `system.configurationRevision` goes, and the split makes the obvious place wrong in a way no check here can see. Today the auto-update feature sets it from the `self` its file closes over (modules/features/agnostic/auto-update.nix:56, `self.rev or self.dirtyRev or null`), and the switch check compares that revision with the deploy branch (modules/agnosticModules/auto-update.nix:82-90). The feature becomes "defaults in the module's own file" (this table), and M5 has a library module close over the flake it is defined in. Once the fleet is in rebelfleet that `self` is neusis, so every machine would record the library's revision instead of the fleet's, and the switch check would look for a neusis commit in rebelfleet's branches. Inside neusis (phases 1 to 4) the two are the same flake, and the derivation comparison evaluates `path:` trees where the value is null on both sides, so it stays "equal" up to the cutover on live machines. Say in 4.4 or 4.5 that the builders (the part evaluated in the consumer's flake) set it from the consumer's `self`, and add a phase 6 check from a git checkout of rebelfleet: each host's `config.system.configurationRevision` equals rebelfleet's HEAD. More generally, list "anything that reads `self.rev` is unexercised by the comparison" among its limits.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Section 4.6: the builders set system.configurationRevision from the flake that is building (the consumer's self.rev), with a test of its own using a stub flake since the comparison cannot see the value; phase 3 step 2 does it; phase 9 step 2 checks on rogue that the revision is rebelfleet's commit.
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds. 4.6 has the builders set system.configurationRevision from the building flake, with a test on a stub flake because the comparison cannot see it; phase 3 step 2 does it and phase 9 step 2 checks the value on rogue.

### T7 (resolved) docs/cleanup-plan.md:722-723 @ 46500cd
```md
| Phase 6 step 8 | Does comin 0.15 follow a private GitHub repository with `auth.access_token_path` on NixOS and on darwin, with signature checks unchanged? What kind of token: a fine-grained read-only one, or a deploy key over ssh? | A deploy key and an ssh remote, or rebelfleet stays public. |
| Phase 6 step 8 | Can the home follower (`neusis-follow`: `git ls-remote` and `git fetch` from cron on a spark, from a user timer on a cslab server) read a private repository with a credential held as a home agenix secret? | A read-only public mirror of the deploy branches, or those homes are switched by hand. |
```
- 2026-12-22 22:47 agent:claude-reviewer: Two readers of the repository break when it is private, and neither queued experiment covers them. (1) `neusis-switch-check` asks GitHub's compare API without credentials (modules/packages/neusis-switch-check/neusis-switch-check.sh:49-62). For a private repository every branch answers 404, the loop falls through, and the check refuses the switch with exit 1. That is the first command of the cutover (phase 7 step 2, `darwin-rebuild switch --flake <rebelfleet>#rogue`), ghost001's `neusis cloud deploy`, and every manual switch afterwards, unless `force-switch` is touched each time, which trains the guard away. With the ssh remote named as the fallback in this row, the module's `https://github.com/…` match fails and the check only warns (modules/agnosticModules/auto-update.nix:76-80), so the guard is gone either way. (2) The home follower does not only `git ls-remote` and `git fetch`: it then runs `nix build <flake>/<rev>#homeConfigurations…` with `flake = "github:leoank/neusis"` (modules/homeModules/home-update.nix:35-36, proot-home.nix:118), which needs Nix's own `access-tokens` or a different flake URL on seven hosts without root. Add both to the experiment rows before phase 6 step 8, and a risk line in section 7.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Phase 8 step 8 now names four readers of the repository, not one: comin, the follower's fetch, the follower's build (to build from the fetched commit instead of github:<rev>, so no Nix token on seven hosts) and the switch check (a credential, or ancestry from a local fetch). Section 6 has an experiment for each; section 7 lists it as a risk; appendix B has the units and hooks as readers; phase 9 step 2 checks the switch check lets the cutover through.
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds. Phase 8 step 8 names the four readers (comin, the follower's fetch, the follower's build, the switch check) with what each needs; section 6 has an experiment before each, section 7 the risk, appendix B the units and hooks as readers, and phase 9 step 2 checks that the switch check lets the cutover through.

### T8 (resolved) docs/cleanup-plan.md:605-606 @ 46500cd
```md
5. Add the test for M6 and a check that the library evaluates with `fleet/` absent
   (the example check does this).
```
- 2026-12-22 22:48 agent:claude-reviewer: "A check that the library evaluates with `fleet/` absent (the example check does this)" is not what the example check does. The example overrides its `neusis` input to the working tree, whose generated `flake.nix` imports both roots (step 2), so every output the example reads from `inputs.neusis` is evaluated with the fleet's modules present. A library file that reads something only the fleet defines still passes. The first time the library is really evaluated without the fleet is phase 7 step 5, after the cutover, where the check is "T0 and T1 pass with the fleet gone". State a check that can be run in phase 4: export the tree, remove `fleet/`, regenerate `flake.nix` for the one root, and run T0, T1 and the example check on that export.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Section 4.11 adds 'The library alone': a CI job that exports the tree, deletes fleet/ and runs T0 and T1 on what is left (dendritic.nix imports fleet/ only when it exists). Phase 5 step 5 adds it; the example check is no longer claimed to show this.
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds. 4.11 adds the library-alone job (export, delete fleet/, T0 and T1; the second import root is conditional), phase 5 step 5 creates it, and the example check is no longer said to show this.

### T9 (resolved) docs/cleanup-plan.md:364-370 @ 46500cd
```md
- `flake.neusis.modules.{nixos,darwin,home}`: lists a consumer adds to what the builders
  import everywhere. rebelfleet puts its fleet-only modules there.
- Modules get no `inputs` or `outputs` specialArgs from the builders *(P2: proposed)*.
  Everything under `modules/` in either repo is a flake-parts file and closes over its
  own `self` and `inputs`. The one reader of the specialArg that is data, not plumbing
  (`nix-settings` builds the registry from every input), takes the inputs as an option
  the builders fill with the consumer's.
```
- 2026-12-22 22:48 agent:claude-reviewer: Items of the target design that no phase step delivers, so an implementer cannot tell when they are due: (a) `flake.neusis.modules.{nixos,darwin,home}` (here; see also T3); (b) the builders no longer passing `inputs`, and `nix-settings` taking the inputs as an option (lines 366-370): phase 2 step 5 stops passing `outputs` only; (c) `labs.<lab>.homeStateVersion` replacing the library default written in neusisOS.nix:405 and hm-system-init.nix:76 (4.2, F8); (d) the pin-moving bot covering the examples (4.8); (e) the fate of `flakeModules.options`, `.lib` and `.darwin-system-defaults` (modules/flakeModules.nix:9-46): 4.8 speaks of `default`, `agenix` and `terranix` only; (f) appendix A's "become lines in rogue" for `features/darwin/setup-keyboard.nix` and the font in `theme.nix`, and `fresh-apps.nix` moving beside `users/ank/_packages.nix`: no step names them. Also phase 4 step 1 says "content does not change in a move commit", which cannot hold for the files that reach others by relative path (`../secrets/rekeyed` in homeModules/secrets.nix:88, `../../../secrets/…` in users/ank/hosts/cslab.nix:37-46); say that path literals are the one allowed change.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Each of the six now has a step: flake.neusis.modules (phase 2 step 3 and 5), the inputs specialArg and nix-settings' option (phase 2 step 6), homeStateVersion (phase 3 step 2), move-pins covering examples (phase 5 step 4), flakeModules.options, .lib and .darwin-system-defaults removed (4.9), the 'lines in rogue' items (phase 2 step 2). A move commit is now said to change paths and the relative paths inside the moved files, nothing else.
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds. Each item has a step now: flake.neusis.modules (phase 2 steps 3 and 5), both specialArgs and the nix-settings option (phase 2 step 6), homeStateVersion (phase 3 step 2), move-pins over examples (phase 5 step 4), the three flakeModules removed (4.9), the lines in rogue (phase 2 step 2); a move commit may change the relative paths inside the moved files.

### T10 (resolved) docs/cleanup-plan.md:164-176 @ 46500cd
```md
F8. **The library's own code has dead and doubled parts.**
- `lib.utils.helloWorld` is the whole of `lib/utils.nix`.
- `mkAdmin`, `mkRegular`, `mkGuest`, `mkLocked` and `mkDynamicUsers` are aliases nobody
  calls.
- `mkNeusisOS` and `mkNeusisDarwinOS` each take arguments "for signature parity" that
  they ignore.
- The home `stateVersion` default `"25.11"` is written in two files with a comment
  asking to keep them in sync.
- System and home `secrets.nix`, and system and home `signing.nix`, repeat each other's
  option declarations.
- `homeModules/claude-remote.nix` and `_msgvault-sync.nix` are used by nothing.
- 28 tool modules are exported apart from their umbrellas and imported by nobody.
- `_` means both "parked" and "live helper directory".
```
- 2026-12-22 22:48 agent:claude-reviewer: Spot-check of the review's facts against the tree: most hold (681 files and 6.9 MB in `old_modules/` with the only submodule; 474 cases in 114 test files; ghost001's 30 imports; the three unused user registries; `features.flake` declared and scaffolded but never written; the two "25.11" defaults; the parity arguments; the 12 system and 45 home modules with 28 tools; the site's navigation ending at ADR-0018; the four CLI and workflow readers of appendix B that were opened). These do not, and three of them change work in phase 1: (1) the user-builder aliases are not "aliases nobody calls": modules/tests/agnosticModules/hm-system-init.test.nix:24-36 and modules/tests/lib/neusisOS.test.nix:33-48 and 125 call `mkAdmin`, `mkRegular`, `mkLocked` and `mkDynamicUsers`, so removing them means rewriting those tests under the case-count rule. (2) Phase 1 step 1 says "the examples and one CLI template call helloWorld": only examples/external-flake/flake.nix:66 does; nothing under `cli/` mentions it. The files that do need changing with `lib/utils.nix` are modules/flakeModules.nix:23 and 60, which list it. (3) `users/ank/services/tailnet-admin.nix` is 397 lines, not 332. (4) Section 8 says seven implemented ADRs wait as `proposed`; docs/decisions/README.md has seventeen `proposed` (0019, 0020, 0023 to 0037), and at least 0029 and 0031 are implemented (registry/deploy-groups/anklab.nix:17-24, users/ank/hosts/cslab.nix:49-58). (5) F8's "28 tool modules … imported by nobody": the umbrellas import them through the export (`self.homeModules.supercharged-shell-yazi`, homeModules/supercharged-shell.nix:85-89), so un-exporting them needs those imports turned into paths. Smaller, in the notebook: RUN-20261222-qkxwx3's Notes say Nix 2.34, rogue runs 2.35.6 (RUN-20261222-qn161j's own result.txt header, same day); the session page still says "nothing is committed" and "no pre-review was run".
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Corrected in 3.3 and phase 1: the aliases are called only by tests, removed with those cases and named in the commit; helloWorld is called by one example and listed twice in flakeModules.nix, no CLI template; tailnet-admin.nix is 397 lines, most of it three programs; seventeen ADRs are proposed, at least seven implemented; the umbrellas import their tools through the exports. The two stale notes (the Nix version on RUN-20261222-qkxwx3, 'nothing is committed' on the session page) are fixed in f95a51f.
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds. F5, F8, phase 1 step 1 and section 8 now match the tree (aliases called only by tests and removed with those cases; helloWorld's one caller and the two flakeModules.nix entries; 397 lines; seventeen proposed ADRs; the umbrellas import through the exports), and f95a51f fixes the Nix version on RUN-20261222-qkxwx3 and the session page.

### T11 (resolved) docs/cleanup-plan.md:633-639 @ 46500cd
```md
Then `examples/lab-server`: a multi-user GPU server with ZFS on disko, the lab data
layout, roles and locked accounts, metrics exporters, built only from library modules
and evaluated by a check. Its acceptance is a parity table: for a fixed list of option
values (kernel modules and parameters, enabled services, ZFS datasets and their
properties, groups, exported filesystems, firewall), the example with oppy's data
against the lab repo's `nixosConfigurations.oppy`, each difference explained. This needs
an experiment first: does the lab repo's flake evaluate from rogue at its own lock?
```
- 2026-12-22 22:48 agent:claude-reviewer: The acceptance of `examples/lab-server` is "the example with oppy's data against the lab repo's `nixosConfigurations.oppy`", but the plan gives oppy's data no place to live. It cannot be in the example: M6 forbids a host's name in the library, its grep test would fail on it, the site facts are to be "options with no default", and neusis is public (disk serials, MAC and IP addresses, the lab's group ids). It is not in rebelfleet's cslab lab either, where oppy is `manage = "homes"`. Say where the parity evaluation's inputs are kept (an untracked or rebelfleet-side file fed to the example, or the lab's repo) and that the parity table itself, which will quote those values, is not committed to the public repo.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Phase 7: the parity table is made as an experiment, nothing site-specific committed. A script evaluates the lab repo's oppy, reads its site data out of that evaluation into a temporary file, builds examples/lab-server with it and compares; the example in neusis carries made-up data. EXP-20261222-s1wbqp shows the lab repo evaluating from rogue in about four minutes.
- 2026-12-22 23:21 agent:claude-reviewer resolved: Holds. Phase 7 makes the parity table an experiment whose script reads oppy's site data out of the lab repo's own evaluation into a temporary file; the example carries made-up data and nothing site-specific is committed. RUN-20261222-s1wc7a's result.txt carries the claim that the lab repo evaluates oppy from rogue.

### T12 (resolved) docs/cleanup-plan.md:580-591 @ 0e740b7
```md
Deploy groups of the two home-only labs. Today those seven homes belong to no deploy
group: each follows the branch its `home-update` names (`deploy/canary`), and no gate
builds them. Under D5 each lab gets one group, `canary`, with `after = null` and
`ci = false`: its branch `deploy/<lab>/canary` moves with every `main` that passes the
shared tests, and the homes build what they follow, as now. Ank confirmed this (D19).
Two things follow:

- These homes no longer wait for rogue's system gate, which today holds `deploy/canary`
  back. `after` does not reach across labs.
- Turning `ci` on for them later needs `ciMatrix` to accept a home-only machine (its
  checks are the `home-<user>@<host>` ones); today it throws for one. That change is in
  phase 3.
```
- 2026-12-22 23:21 agent:claude-reviewer: D19 needs two changes to the promotion tool that no step names, and one of them can reach rogue before the cutover. (1) Gating is one flag for the whole run: `neusis-promote` moves every group without `after` to the candidate when `--gated true` and holds them all otherwise (modules/packages/neusis-promote/neusis-promote.sh:145-151; promote.yml passes one `GATED`). "Moves with every main that passes the shared tests" for cslab and lmb, while anklab's canary still waits for rogue's build, needs a gate per group. Phase 3 step 5 and phase 8 step 7 say only "iterate over labs". (2) Until the cutover all three canary groups have `branch = "deploy/canary"` (phase 3 step 1). If the per-group gate is implemented in phase 3 together with `ciMatrix`, an ungated cslab or lmb group moves `deploy/canary` on a commit whose rogue build failed, and rogue and curiosity follow that branch. Say that before the cutover the two home-only groups are not promoted on their own (they share anklab's branch and its gate, as today), and that the per-group gate arrives with the separate branches in phase 8; the phase 3 check "the same promotion plan as before" should say it is compared for anklab's groups, since the plan gains two entries. (3) Group names stop being unique: there will be three groups called `canary`. The groups file, the soak records in `refs/notes/neusis-deploy` ("<group> <epoch>", read back by name at lines 117-121), `DEPLOY_HOLD`, the report and the alert titles in promote.yml are all keyed by the bare group name, and the default `SIGNERS_CMD` renders `registry.signers.anklab`. They need `<lab>/<group>` keys and per-lab signers; add that to the step that makes the workflows iterate over labs.
- 2026-12-22 23:23 agent:claude addressed in c0d6087: Section 4.8 now creates the two home-only groups in rebelfleet (phase 8 step 3), not in neusis: until cutover cslab and lmb have no group and their homes keep their own branch setting (phase 3 step 1), so nothing ungated shares deploy/canary with rogue. It lists what the promotion tool lacks: a gate per group, keys qualified by lab (groups file, soak notes, DEPLOY_HOLD, report, alert titles), signers from the group's lab. Phase 6 step 2 makes those changes with new promote cases, and warns that stable waits one more soak period after the key change.
- 2026-12-23 00:01 agent:claude-reviewer resolved: Holds. 4.8 and phase 3 step 1 give cslab and lmb no deploy group while the fleet is in neusis, so nothing ungated shares deploy/canary with rogue; the groups are created in rebelfleet (phase 8 step 3). 4.8 lists the three things the promotion tool lacks and phase 6 step 2 makes them, with promote cases for two labs sharing a group name and for an ungated group beside a gated one, and warns Ank that stable waits one more soak after the key change.

### T13 (resolved) docs/cleanup-plan.md:433-447 @ 0e740b7
~~~md
```nix
labs.cslab.access = {
  roles = {
    admin  = [ "login" "sudo" "containers" "virt" "data" "nix-trusted" ];
    member = [ "login" "containers" "data" ];
    guest  = [ "login" ];
  };
  bindings = [
    { users = [ "ank" ];               role = "admin";  machines = "*"; }
    { users = [ "amunoz" "shsingh" ];  role = "member"; machines = [ "oppy" ]; }
  ];
  forbids = [                          # an account kept, with its data, but closed
    { users = [ "ngogober" ]; permission = "login"; machines = "*"; }
  ];
};
~~~
- 2026-12-22 23:21 agent:claude-reviewer: The access example names three real members of the lab (`amunoz`, `shsingh`, `ngogober`), and shows one of them as the account that is "kept, with its data, but closed". The same names are in notes/runs/RUN-20261222-s1wbbv/model.nix and its result.txt, which 4.5 makes "the starting point" for the library's fixtures. That is against the plan's own rules: section 7 says the lab's people "are not copied into either repo", M6 keeps persons out of the library, and every `docs/**/*.md` is published by the site (appendix D). The names are already in `old_modules/` (old_modules/users/cslab.nix:119-129), so nothing new leaks, but this puts them, with one person's account state, in a design document and in what will become test fixtures, and they stay after `old_modules/` is removed. Use made-up users here, and either rerun the run with a made-up model (it takes seconds) or say in phase 4 step 5 that the fixtures are written fresh and `model.nix` is not copied. Ank's call if he would rather keep them.
- 2026-12-22 23:23 agent:claude addressed in 5fb961a: The sample's users are made up now (alice, bob, carol) in model.nix and its script, rerun with the same result (60 compared, 24 allowed by each, 0 mismatches) and re-recorded; the plan's example in 4.5 likewise (c0d6087), with a line saying so. The earlier commits keep the names, as old_modules does; Ank accepted the published history (D18).
- 2026-12-23 00:01 agent:claude-reviewer resolved: Holds. The 4.5 example and RUN-20261222-s1wbbv's model.nix and result.txt use made-up users (alice, bob, carol); the run was recorded again at 5fb961a with the same counts and its result.txt matches the recorded sha256. The earlier commits and this review's own quoted text keep the names, which D18 covers.

### T14 (resolved) docs/cleanup-plan.md:803-807 @ 0e740b7
```md
3. Fleet-only features (saarthi-hub, nitya-server, nitya-token-probe, leoank-peer-relay,
   metrics-hub, anvesana-monitor, the three of sandhi) become modules with an `enable`,
   exported as `nixosModules.*` or `darwinModules.*` and listed in a new option,
   `flake.neusis.modules.{nixos,darwin,home}`, which the builders import everywhere
   (4.6). Their files stay where they are until phase 5 moves them.
```
- 2026-12-22 23:21 agent:claude-reviewer: Four small things left in the second draft. (1) Library or fleet for metrics: this step lists `metrics-hub` and `anvesana-monitor` among the fleet-only features, 4.8 puts "metrics wiring" in `fleet/`, and appendix A sends all three metrics features to the library's `modules/metrics/` in phase 5 (asked in T3, not answered). M6 decides it file by file; say which files go where. (2) Phase 6 turns `cli/` into three programs and ships only the repo group to people without Nix, but appendix B does not list the two readers that makes stale: `.github/workflows/cli-release.yml` with `cli/.goreleaser.yaml`, and `cli/install.sh`. (3) F13 says `mkNeusisOS` and `mkNeusisDarwinOS` "each take eleven named arguments"; each takes nine (modules/lib/neusisOS.nix:260-279, 295-320). (4) EXP-20261222-s1waj4's Conclusion says admin plus locked gives "the password `!` and also a password file"; RUN-20261222-s1waew's result.txt shows `hashedPassword "!"` and no line about a password file. Print `hashedPasswordFile` in the script or drop the clause.
- 2026-12-22 23:23 agent:claude addressed in c0d6087: Metrics is library everywhere: phase 2 step 3 no longer lists it as fleet-only and says how it joins the default sets, 4.8's fleet/ no longer has it. Appendix B has cli-release.yml, .goreleaser.yaml and install.sh as readers, and phase 6 step 6 updates them. F13 says nine arguments. The clause about a password file is gone from EXP-20261222-s1waj4's conclusion (5fb961a).
- 2026-12-23 00:01 agent:claude-reviewer resolved: Holds. Metrics is library in phase 2 step 3, 4.8 and appendix A alike; appendix B lists cli-release.yml, .goreleaser.yaml and install.sh and phase 6 step 7 updates them; F13 says nine arguments; the password-file clause is gone from EXP-20261222-s1waj4's Conclusion.

### T15 (resolved) docs/cleanup-plan.md:1279-1307 @ 5c9ce30
```md
6. The three instruction files agents read (D25), each checked line by line against the
   finished state, every command in them run once:
   - **neusis `AGENTS.md`**: a library. The layout of 4.7, the rules M1 to M6, how to
     add a capability and its tests, `neusis test` and its `--changed`, the ladder, the
     comparison tool, the consumer examples, the notebook. Nothing about machines,
     secrets or deploy branches, and no command that switches anything.
   - **rebelfleet `AGENTS.md`**: a fleet. The labs and where a machine, a user's home, a
     secret and a stack live; what is Ank's to run (switches, rekeying, applying a
     stack, the cutover's leftovers); `neusis test`, `neusis machine diff`, `neusis
     access`; the deploy branches per lab; that a change to a module's behaviour is
     made in neusis and arrives by a lock bump, and how a capability is grown here and
     moved there (4.15); its own notebook.
   - **The agent-harness guidelines file** (`agent-harness/AGENTS.md`, installed as each
     agent's global instructions on every machine). Its *Nix Everywhere* section says
     the machines are configured by neusis and that a change is made "in the neusis
     checkout": after the cutover that is wrong on every machine. It must say that the
     fleet is rebelfleet, built on the neusis library; which repo a change belongs in
     (a dotfile, a machine, a home, a secret: rebelfleet; what a module does: neusis,
     then a lock bump); the rebuild commands with rebelfleet's flake; the tell-tales as
     they are then; and the CLI's new command names. By phase 5 the file's personal
     sections are Ank's default in `users/ank`, and whatever the library capability
     still ships as a default names no person and no repository (M6).

   Two of the three cannot wait for this step, and are written earlier in a first
   version that this step then verifies: rebelfleet's `AGENTS.md` exists from the first
   commit there (phase 8), since agents work in that repo from then on; and the
   guidelines file is corrected in rebelfleet before the cutover, so that the switch
   that moves a machine to rebelfleet also installs instructions that point at it
   (phase 9).
```
- 2026-12-23 00:05 agent:claude-reviewer: The third file cannot wait either. neusis's own `AGENTS.md` is rewritten only here, at the end, but the phases before it make it wrong line by line, and every agent working in this repo is told to follow it exactly: the implementer, who starts each phase with a fresh context, and Ank's other sessions on `main` while the refactor runs (section 1). What it will be telling them: "dispatch on `options ? systemd` / `options ? launchd`" (AGENTS.md:60-63; phase 2 replaces that with `_class`, M3); "Reusable modules go in `agnosticModules/`; opinionated wiring goes in `features/`; machines import modules + features" (64-65; gone after phases 2 and 3); a test "at the mirrored path under `modules/tests/`", evaluated through `self.neusis.lib.tests.{evalHm,evalDarwin,evalNixos}` (107-109; phase 5 puts tests beside sources with other helper names); `neusis cloud deploy ghost001` and `nix run .#neusis-test` (85-87; renamed in phase 6, with no aliases by D1). An agent that follows the file after phase 2 writes new code in the shape the phase just removed, and after phase 6 runs commands that do not exist. The project page's *Design* bullets (notes/README.md:51-59), which AGENTS.md sends agents to first, say the same two things. Treat both as readers under 4.12: a phase that changes a convention or a command they state corrects those lines in the same phase (a few lines each time), and this step stays the full rewrite and the line-by-line check. D25 asks for the files to be right at the end; it does not ask for this one to be wrong until then.
- 2026-12-23 00:08 agent:claude addressed in cf70878: A rule for the implementer now says it: a phase that makes a line of AGENTS.md, or of the project page's Design bullets, false corrects that line in the same phase; the examples you gave are named there. Phase 10 step 6 keeps the rewrite as a whole and says each phase has kept the lines true.
- 2026-12-23 00:13 ank resolved

### T16 (resolved) docs/cleanup-plan.md:919-930 @ 5c9ce30
```md
**The move.**

1. Ready when: it has run on at least one machine through a deploy cycle; it has
   tests; M6 holds.
2. In neusis: add the directory under `modules/`, with its tests and docs. The default
   sets and the inert test pick it up. An ADR if it is a decision.
3. In the fleet, in one commit: bump the `neusis` input, delete the fleet's copy and its
   entry in `flake.neusis.modules`, keep the option values. One commit, because both
   copies present is the "declared twice" error.
4. The check: `neusis machine diff <before> WORKTREE` in the fleet reports every root
   equal. The same module from another place gives the same machines; anything else is
   explained from the tool's output before the commit.
```
- 2026-12-23 00:05 agent:claude-reviewer: The move's check, "every root equal", holds only under conditions the procedure does not state, so as written it will usually fail for reasons that have nothing to do with the move. (1) Step 3 bumps the `neusis` input in the same commit. Unless the fleet's lock was already at the neusis commit just before the capability was added, the bump brings every other library change since the last bump, and the roots differ for those. Say: bump to the parent of the library's move commit first, as an ordinary bump with its own comparison, then the move commit bumps exactly one commit. (2) What the module closes over changes owner. In the fleet its packages and its CLI extension are built by the fleet's flake from the fleet's nixpkgs, and an upstream module it sits on comes from the fleet's lock; in neusis, by M5 and 4.9, they come from neusis's flake, neusis's nixpkgs and neusis's lock. The same module then gives different derivations whenever the two repos' pins differ, which 4.9 allows ("the three pins a consumer must own"; RUN-20261222-s1wb8d built a consumer on 27.05 against a library on 26.11). Say what makes it equal: the capability's packages are built from the machine's `pkgs` rather than from the defining flake's `packages`, and step 2 adds any upstream input to neusis at the revision the fleet has locked; or say plainly that with different pins the check is "the differences are the capability's own packages and upstream module, each named", via `--expect`. RUN-20261222-sxjk5j shows the harness works in a consumer; no run shows a module moved between two flakes comparing equal, so this check is a prediction until one does.
- 2026-12-23 00:08 agent:claude addressed in cf70878: Section 4.15's move is now two commits in the fleet (a bump to the commit before the capability, compared on its own, then the move alone), and it states the condition: the library's nixpkgs follows the fleet's, likewise any other input both have, or the difference is listed with --expect. EXP-20261223-03nxx8 (144bb19) is the run you missed: equal with the follows, different on the library's own pin, starting at the package. Phase 8 gains step 3, rebelfleet's inputs first, for the same reason.
- 2026-12-23 00:13 ank resolved

### T17 (resolved) docs/cleanup-plan.md:825-845 @ 5c9ce30
```md
| `seededBuilders` | moves to the `builds` capability's own test |
| `mkVmTest pkgs { … }` | `t.vm { … }`; a VM test stays a check, in `<name>.vm.nix` beside its capability |
| (new) | `t.inert { class, modules }`, the inert case of 4.11 for any module list |

**One scheme for check names** (D24): `<kind>-<name>`, with a fixed list of kinds.

| Kind | What the check is | Today |
|------|-------------------|-------|
| `nixos`, `darwin`, `home` | a configuration builds | the same |
| `pkg` | a package builds | the same |
| `vm` | a NixOS VM test | the same |
| `stack` | a terranix stack validates | `tofu-validate-<stack>` |
| `run` | a program's own cases run | `gclb-cases`, `neusis-promote-cases`, `neusis-switch-check-cases`, `kalam-zero-headless…` |

`check-flake-file` is flake-file's own and keeps its name. The workflows that read a
renamed check change in the same commit (appendix B).

**The runner is `neusis test`** (D23): the executable `neusis-test`, which the CLI
finds as an extension. It is a script in a file of its own, with the sharding it has
today.

```
- 2026-12-23 00:05 agent:claude-reviewer: Three small things in the harness design. (1) `seededBuilders` does not serve one capability's test: of its three users, two are machine tests (modules/tests/machines/rogue.test.nix:96, ghost001.test.nix:178; the third is features/agnostic/distributed-builds.test.nix). If it moves into the `builds` test file, which under D21 holds cases only, the two machine tests in `fleet/` (later rebelfleet) lose it and their cases fall under the case-count rule. Keep it reachable: a helper the `builds` capability exports to tests, not a local of one test file. F16's "four files" counts the harness itself. (2) The check-name scheme has "a fixed list of kinds", but two of today's checks fit none and are in neither table: `auto-update-hook-darwin` (aarch64-darwin) and `kalam-zero-init-matches-x86_64-linux` (both other systems); `nix eval .#checks` at HEAD lists them. Give them a kind in phase 5 step 7, and note that the comparison's `--checks` will report every renamed check as missing and extra in that commit. (3) Two names are used before the step that makes them: phase 3 step 2 adds `t.eval.fleet` and `t.eval.machine`, while the context `t` and the `t.eval.*` shape arrive in phase 5 step 1; and phase 5 step 5 has the example's job "run its tests" through `flakeModules.testing`, whose runner 4.9 describes as `neusis test`, which is phase 6 step 4. Both are doable with today's harness and runner; say so in the steps. Also the header still reads "second draft … threads T1 to T11". Checked in favour of the text: every test file that defines a group defines exactly one (111 files; the other three define checks), so naming a group after its file loses nothing; and nix-unit 2.35.1 accepts a path as a group name (tried with `"tailscale/tailscale"`).
- 2026-12-23 00:08 agent:claude addressed in cf70878: seededBuilders stays a helper, defined in builds/ and reached as t.builds.seeded (4.14 and phase 5 step 2), so the two machine tests keep their cases. The run kind is 'something is run and passes or fails' and lists auto-update-hook-darwin and kalam-zero-init-matches-x86_64-linux. Phase 3 step 2 says the fleet and machine evaluators are functions of today's lib.tests until phase 5 names them; phase 5 step 5 says the example's tests run with today's runner until phase 6. The header no longer says second draft and names T1 to T17.
- 2026-12-23 00:13 ank resolved
