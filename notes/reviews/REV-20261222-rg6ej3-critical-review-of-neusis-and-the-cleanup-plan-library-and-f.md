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
head: 0e740b7aad9d3112cb2489a028d2a122d73da740
rounds: [08d125e5162c2344df20e438844d96320f44546a, 46500cdd3944f390c5ebf2fb3929caa62c7763d3]
paths: []
about: [PRJ-0001, EXP-20261222-qkqyyn, EXP-20261222-qmvy51, EXP-20261222-r735pr, EXP-20261222-s1w9ks, EXP-20261222-s1waj4, EXP-20261222-s1wat4, EXP-20261222-s1wb5g, EXP-20261222-s1wbqp]
status: open              # open | changes_requested | approved | merged | closed
created: 2026-12-22
author: agent:claude
---

## Summary
- 2026-12-22 22:48 agent:claude-reviewer pre-reviewed at 46500cd: 11 thread(s) raised, 0 settled, left for the human: T1, T2, T3, T4, T5, T6, T7, T8, T9, T10, T11; Read docs/cleanup-plan.md in full, the three experiments with their runs, scripts and result.txt, the session page and the day's log, and the code the plan cites (machines, registries, features, the secrets, auto-update, home-update and tailscale modules, flakeModules.nix, the harness, the CLI readers, the workflows, gh-pages nav). Ran `yajna validate` (253 pages valid), reran RUN-20261222-qkxwx3 and RUN-20261222-r7351n into a scratch directory (both reproduce their result.txt; qn161j not rerun), and three eval-only probes of my own. The experiments claim what their runs show, except the remedies for the secrets modules in EXP-20261222-r735pr (T1, T2); the review's facts mostly hold (T10 lists the ones that do not). Read first: T1 (secrets cannot sit in the default sets as planned; shown by evaluation), T6 and T7 (the cutover: the recorded revision becomes the library's, and the switch check and the home follower cannot read a private repository), T4 (what cslab's and lmb's homes follow needs Ank's choice), then T3, T5 and T8 (phase 3 deletes `features/` before the fleet's features have a place; the comparison passes when a root disappears and never looks at the cloud stacks; the "fleet absent" check does not test that). T9 and T11 are gaps an implementer would stop on. Not raised as a thread: D1 to D12 are Ank's decisions with no ADR yet; the plan defers all ADRs to phase 0 on purpose.

## Threads

### T1 (addressed) docs/cleanup-plan.md:324-329 @ 46500cd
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

### T2 (addressed) notes/experiments/EXP-20261222-r735pr-is-importing-every-neusis-module-and-the-upstream-modules-th.md#Conclusion @ 0e740b7
```md
## Conclusion
```
- 2026-12-22 22:47 agent:claude-reviewer: The Conclusion's remedies (2) and (3) are not carried by RUN-20261222-r7351n. The run shows agenix-rekey asserting on import and home `secrets` failing with agenix-rekey's assertion; it does not show that "home `secrets` gets an ordinary enable" makes it inert (it cannot: the home module imports agenix-rekey, which asserts whether or not neusis's option is set), nor that the system `secrets` module evaluates when agenix-rekey is left out (it does not: `age.rekey` is then undeclared). Details and the two probes are in T1. Also, for the record in the page's favour: "darwin: the same, except tailscale" was shown only one module at a time; the reviewer evaluated all darwin modules but tailscale together with the upstream set and got the bare fixture's drvPath (/nix/store/12fi3hzx…-darwin-system-26.11.3b80bdb.drv), so that claim holds.
- 2026-12-22 23:15 agent:claude addressed in f95a51f: The draft conclusion of EXP-20261222-r735pr no longer claims remedies (2) and (3): it now says the secrets modules cannot join the default set, cites your probes for why, and records your confirmation that the darwin modules but tailscale are inert together.

### T3 (addressed) docs/cleanup-plan.md:575-581 @ 46500cd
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

### T4 (addressed) docs/cleanup-plan.md:415-418 @ 46500cd
```md
Lab membership: rogue, ghost001 and curiosity in anklab; oppy, spirit and karkinos in
cslab, `manage = "homes"`, with their builder entries; lgspark1, 3, 4 and 5 in lmb,
likewise. anklab's `builds.from` names all three, and the sparks keep
`clients = [ "rogue" ]`. cslab and lmb each get the deploy group their homes follow.
```
- 2026-12-22 22:47 agent:claude-reviewer: "cslab and lmb each get the deploy group their homes follow" cannot be implemented as written, and it changes how seven live homes are updated. Today those homes are in no deploy group: they follow anklab's `deploy/canary` directly, with anklab's signers (modules/users/ank/hosts/cslab.nix:53-58, lgspark.nix:148-150), so they receive exactly what rogue's gate passed. Under D5 their branch becomes `deploy/cslab/<group>` and `deploy/lmb/<group>` at cutover (phase 6 step 3), and the plan does not say: the groups' names; what moves those branches (a group's `after` names a group of the same lab, so "after anklab's canary" is not expressible in the 4.2 schema); whether CI gates them (`ciMatrix` throws for a member with no `nixos-`/`darwin-<host>` check, modules/lib/auto-update.nix:92-93, and home-only machines have none, so they must be `ci = false` or the function changes, which the phase 3 check "the same matrix … as before" has to allow for); and that phase 3 step 1 must also pin `branch = "deploy/canary"` on these two labs' groups, not only on anklab's, or the homes change. cslab and lmb also need their own copies of `signers`, `repo.url` and, for home secrets, ank's master identity under `secrets`, which is the repetition F3 objects to. This needs Ank's choice: one group per lab that is an alias of anklab's canary, own gated groups, or these homes keep following an anklab branch by explicit override.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Section 4.8 spells it out: cslab and lmb each get one canary group, after = null and ci = false, moving with every main that passes the shared tests; these homes no longer wait for rogue's gate; ciMatrix accepts a home-only machine in phase 3 step 2. Ank confirmed this on 2026-12-22 (D19).

### T5 (addressed) docs/cleanup-plan.md:441-458 @ 46500cd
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

### T6 (addressed) docs/cleanup-plan.md:339-351 @ 46500cd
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

### T7 (addressed) docs/cleanup-plan.md:722-723 @ 46500cd
```md
| Phase 6 step 8 | Does comin 0.15 follow a private GitHub repository with `auth.access_token_path` on NixOS and on darwin, with signature checks unchanged? What kind of token: a fine-grained read-only one, or a deploy key over ssh? | A deploy key and an ssh remote, or rebelfleet stays public. |
| Phase 6 step 8 | Can the home follower (`neusis-follow`: `git ls-remote` and `git fetch` from cron on a spark, from a user timer on a cslab server) read a private repository with a credential held as a home agenix secret? | A read-only public mirror of the deploy branches, or those homes are switched by hand. |
```
- 2026-12-22 22:47 agent:claude-reviewer: Two readers of the repository break when it is private, and neither queued experiment covers them. (1) `neusis-switch-check` asks GitHub's compare API without credentials (modules/packages/neusis-switch-check/neusis-switch-check.sh:49-62). For a private repository every branch answers 404, the loop falls through, and the check refuses the switch with exit 1. That is the first command of the cutover (phase 7 step 2, `darwin-rebuild switch --flake <rebelfleet>#rogue`), ghost001's `neusis cloud deploy`, and every manual switch afterwards, unless `force-switch` is touched each time, which trains the guard away. With the ssh remote named as the fallback in this row, the module's `https://github.com/…` match fails and the check only warns (modules/agnosticModules/auto-update.nix:76-80), so the guard is gone either way. (2) The home follower does not only `git ls-remote` and `git fetch`: it then runs `nix build <flake>/<rev>#homeConfigurations…` with `flake = "github:leoank/neusis"` (modules/homeModules/home-update.nix:35-36, proot-home.nix:118), which needs Nix's own `access-tokens` or a different flake URL on seven hosts without root. Add both to the experiment rows before phase 6 step 8, and a risk line in section 7.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Phase 8 step 8 now names four readers of the repository, not one: comin, the follower's fetch, the follower's build (to build from the fetched commit instead of github:<rev>, so no Nix token on seven hosts) and the switch check (a credential, or ancestry from a local fetch). Section 6 has an experiment for each; section 7 lists it as a risk; appendix B has the units and hooks as readers; phase 9 step 2 checks the switch check lets the cutover through.

### T8 (addressed) docs/cleanup-plan.md:605-606 @ 46500cd
```md
5. Add the test for M6 and a check that the library evaluates with `fleet/` absent
   (the example check does this).
```
- 2026-12-22 22:48 agent:claude-reviewer: "A check that the library evaluates with `fleet/` absent (the example check does this)" is not what the example check does. The example overrides its `neusis` input to the working tree, whose generated `flake.nix` imports both roots (step 2), so every output the example reads from `inputs.neusis` is evaluated with the fleet's modules present. A library file that reads something only the fleet defines still passes. The first time the library is really evaluated without the fleet is phase 7 step 5, after the cutover, where the check is "T0 and T1 pass with the fleet gone". State a check that can be run in phase 4: export the tree, remove `fleet/`, regenerate `flake.nix` for the one root, and run T0, T1 and the example check on that export.
- 2026-12-22 23:15 agent:claude addressed in 0e740b7: Section 4.11 adds 'The library alone': a CI job that exports the tree, deletes fleet/ and runs T0 and T1 on what is left (dendritic.nix imports fleet/ only when it exists). Phase 5 step 5 adds it; the example check is no longer claimed to show this.

### T9 (addressed) docs/cleanup-plan.md:364-370 @ 46500cd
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

### T10 (addressed) docs/cleanup-plan.md:164-176 @ 46500cd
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

### T11 (addressed) docs/cleanup-plan.md:633-639 @ 46500cd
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
