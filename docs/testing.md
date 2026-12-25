# Testing neusis — design and work scope

Status: sections 3.2, 3.4, 3.6 and 7.3 are how tests are written now (ADR-0051,
2026-12-23). The rest is the design as first implemented (2026-10-06), with the paths and
names of then: phases 0–7 of the work scope are
in, including the NixOS VM tier; phase 8 is deferred. Section 6 lists what the suite found. Decisions
marked ✅ are final; section 5 records how each open question was settled.

Quick start:

```bash
nix run .#neusis-test                                 # T0, this system's test set, 3 parallel shards (~80 s)
neusis test --system x86_64-linux                     # T0, the Linux set (from a Mac too); in the dev shell it is `neusis test`
neusis test tailscale modules/builds/client.test.nix  # the groups that start so, by name or by path (seconds)
neusis test --changed                                 # what the change since main can reach, each with its reason
neusis test --jobs 1                                  # one nix-unit process, results as they come (~3 min)
neusis test --checks [--kind vm] [--list]             # T1 for this system's checks; --build builds them
neusis test --checks --changed                        # only the checks whose derivation differs from main's
nix flake check --no-build --all-systems              # T1 (~40 s)
nix build .#checks.aarch64-darwin.darwin-rogue        # T2, one check
nix build .#checks.x86_64-linux.vm-neusis-os -L        # T3, one VM test (on a KVM builder)
neusis machine diff HEAD WORKTREE                      # a refactor: every system, home and package the same derivation (ADR-0046)
```

`--changed` picks eval tests by location, since a case has no derivation to compare: a changed
test file is its group; another file of a capability is the capability's groups and those of every
directory that mentions it; `core/`, `testing/`, `flake/`, the lock and any file no rule knows are
everything (`modules/testing/neusis-test/select.py`). It can miss a dependency that no file names,
so it is for the loop while working: CI, and the end of a piece of work, run everything. With
`--checks` it is exact.

## 1. Why

Today the only automated check in the flake is `check-flake-file` (is the
generated `flake.nix` in sync). Everything else is the manual "verification
ladder" in `AGENTS.md`: `nix eval` the two darwin hosts and two home configs,
then `nix build` them. That ladder has real gaps:

- **`mkNeusisOS` and every NixOS branch of the agnostic modules are never
  evaluated.** The live registry only has darwin hosts, so the `systemd`
  side of `tailscale`, `kanata`, `build-server`, `hm-system-init`, and the
  `initialHashedPassword` / role-group logic in `neusisOS.nix` have zero
  coverage. The `options ? launchd` / `options ? systemd` dispatch trick
  (porting log, 2026-08-16) is exactly the kind of thing that silently
  breaks on one platform.
- **Module behaviour is only tested through the two real machines.** An
  option that no machine sets (e.g. `brave.useHomebrew`, tailscale
  `forceHostName`, every disabled `tools.*`) is unexercised.
- **Upgrades surface as surprises.** The 26.05 bump found `gh-copilot`
  removed, `nodePackages` gone, yazi's wrapper renamed, nixvim option
  moves. Each was caught by hand-running the ladder and reading warnings.
- **The public API (`flakeModules.*`, `flake.neusis.lib.*`) has no
  consumer-side test.** `examples/` exists but nothing evaluates it.
- `stateVersion` policy ("never bump when bumping nixpkgs") is a
  convention in prose only.

## 2. How the Nix community tests

| Level | What it checks | Tools in use | Cost |
|---|---|---|---|
| **Pure eval unit tests** | Library functions, option defaults, assertion messages | `lib.runTests` (nixpkgs), **`nix-unit`** (nix-community), `namaka` (snapshots on top of nix-unit) | seconds |
| **Module eval tests** | Instantiate the module system with a tiny config, assert on `config.*` | `lib.evalModules` / `nixosSystem` / `darwinSystem` / `homeManagerConfiguration` + one of the above runners | seconds |
| **Module build tests** | Build the generated files and grep them | home-manager's `nmt` ("nix module tests": `assertFileExists`, `assertFileContent`); nix-darwin's `tests/*.nix` shell checks on `$out` | minutes, needs the closure |
| **Closure / build checks** | The whole system or home actually builds | `checks.<sys>.<name> = darwinConfigurations.x.system` so `nix flake check` covers it | minutes to hours |
| **VM integration tests** | Services really start, ports open, files land | `pkgs.testers.runNixOSTest` (NixOS only; needs KVM or a linux builder with the `nixos-test` feature) | minutes per test, Linux only |
| **Static checks** | Formatting, dead code, anti-patterns | `treefmt`, `nixfmt`, `statix`, `deadnix` | seconds |

Patterns worth copying:

- **nixpkgs** keeps `lib/tests/` as `lib.runTests` suites, run by a
  derivation that fails when the result list is non-empty.
- **home-manager** gives every module a `tests/modules/<name>/` directory
  with `*.nix` configs plus `nmt` assertions on the built `home-files`.
- **nix-darwin** builds a full system per test and greps the result.
- **Dendritic flakes** (mightyiam/infra, drupol/infra, vic/dendrix) co-locate
  a `checks` or `tests` flake-parts file next to the feature it tests,
  and let import-tree pick it up; `nix flake check` is the single entry
  point.
- **nix-unit** supports `expectedError = { type; msg; }` — the only runner
  that can assert on *thrown* errors and their messages. neusis's library
  is assertion-heavy (`mkNeusisOS` password guard, Darwin `nixpkgs`
  override guard, tailscale `defaultProfile`), so this matters.

## 3. Design

### 3.1 Four tiers, one entry point each

| Tier | Command | Runs in | Covers |
|---|---|---|---|
| **T0 eval unit** | `nix run .#neusis-test` (= `nix-unit` over `.#tests.<system>`, its groups dealt round-robin to `--jobs` parallel processes, default 3: EXP-20261210-139qnt) | ~80 s per test set (428 tests; ~3 min as one process) | lib, options, every module and feature at eval level, machine invariants |
| **T1 eval flake** | `nix flake check --no-build --all-systems` (warm store); on a cold store realise `.#darwinConfigurations.rogue.pkgs.base16-schemes` first, or instantiate `checks.<system>` with `nix eval` — see §7.5 | ~40 s | every `checks.*` derivation instantiates (= today's `drvPath` ladder, automated) |
| **T2 build** | `nix flake check` or `nix build .#checks.<sys>.<name>` | minutes–hours | systems, homes, packages really build |
| **T3 VM** | `nix build .#checks.<linux-system>.vm-<name>` | 2–10 min each | NixOS VMs: full fixture machine, services under systemd, a two-node build cluster, home bundles, packages |
| **T4 live** (manual, never CI) | `nix run .#<stack>.plan -- -detailed-exitcode`; after a deploy the smoke check in `docs/cloud/tutorial.md` §5 | ~1 min | the cloud stacks against the real tenancy (0 = no drift, 2 = changes), the bootstrapped host (tailscale name, agenix secrets, no failed units, `nixos-version`) |

T0 is the default developer loop and the bulk of the new code. T1/T2 are
mostly glue: wrap what already exists as `checks`. T3 is described in
section 7. T4 is the only rung that touches something outside Nix (the
OCI tenancy and a live host); it is read-only by construction (`plan`,
`systemctl --failed`, …) and needs the operator's `tf.env`, so it is run
by hand after an infra or host change, never by CI. The offline half of
the cloud code sits lower: `checks.<sys>.stack-<stack>` (T2,
`tofu validate` with Nix-provided plugins) and the terranix-module and
machine unit tests (T0).

### 3.2 Where tests live

Beside what they test: `modules/tailscale/tailscale.test.nix` tests
`modules/tailscale/tailscale.nix`, and so in `fleet/`. import-tree picks them up; a VM test
is `<name>.vm.nix`. (Until 2026-12-23 they were in a mirror tree, `modules/tests/`; ADR-0040
says why that ended.) `flakeModules.*` import files by explicit path, so test files never
leak to consumers.

A test file is its cases. The harness gives the context and names the group after the file,
here `tailscale/tailscale`:

```nix
{ self, ... }:
{
  tests =
    { t, pkgs, lib, ... }:
    {
      test-enabled-runs-the-daemon = {
        expr =
          (t.eval.nixos {
            modules = [
              self.nixosModules.tailscale
              { neusis.tailscale.enable = true; }
            ];
          }).services.tailscale.enable;
        expected = true;
      };
    };
}
```

`modules/testing/` has the harness (`_harness.nix`), the runner (`neusis-test.sh`), the
fixtures (`_fixtures/`: base modules per platform and one small fleet) and `fleet-diff/`.

### 3.3 Runner ✅ nix-unit, no new flake input (initially)

| | Pros | Cons |
|---|---|---|
| **`nix-unit` from nixpkgs 26.05 (v2.34.2), plus a `perSystem.tests` option transposed to `flake.tests.<system>` and a `packages.neusis-test` wrapper (`nix run .#neusis-test`) ✅** | No new input; richest diffs; `expectedError`; `nix-unit --flake .#tests.x86_64-linux` from a Mac evaluates the Linux variants without building anything | T0 is not part of `nix flake check` |
| `inputs.nix-unit` + its flake-parts module | Adds `checks.nix-unit` so `nix flake check` runs T0 too | New input; the check derivation has to be handed *every* flake input (`nix-unit.inputs`) to evaluate offline — 22 inputs incl. homebrew-core; re-evaluates uncached in a sandbox |
| `lib.runTests` + `runCommand` | Zero tooling | Poor diffs; cannot assert thrown errors (only `tryEval`); the test *is* a derivation so iteration is slower |
| `namaka` snapshots | Catches any drift in generated files (would have flagged yazi `yy`→`y`) | Snapshot files to re-bless on every HM bump; noisy for a config repo |

We can add the nix-unit input later if we want T0 inside `nix flake
check`; nothing in the test files would change.

The runner is a package rather than a devShell entry because the devShell
is being moved to `modules/flake/shell.nix` in parallel work; add
`config.packages.neusis-test` to it once that lands.

### 3.4 The context: `t`

| Helper | What it gives |
|---|---|
| `t.eval.nixos`, `.darwin`, `.home` `{ modules, system ? … }` | the `config` of a bare machine, or of alice's home, with the modules beside it |
| `t.eval.machine <name>` | the `config` of a machine of the fixture fleet, built as the builders do |
| `t.eval.fleet { labs; users; }` | a consumer's whole flake, through the schema |
| `t.inert { class, modules }` | a case: the modules change nothing until something is enabled |
| `t.failedAssertions cfg`, `t.pkgNames pkgs`, `t.hasPkg name pkgs` | `[ ]` when every assertion holds; the names in a package list |
| `t.fixtures` | the fixtures: `users`, `lab`, `hostPubkey`, `placeholder`, … |
| `t.builds.seeded` | a capability's own helper, defined in its directory and reached under its name |

Beside `t`: `pkgs` (one per system, with neusis's overlays), `lib`, `system`, and the
perSystem `config`. A VM test uses the perSystem argument `vmTest`.

The group `neusis-modules` is made with no case written: what a flake lists in
`flake.neusis.modules` changes nothing until it is enabled. `flakeModules.testing` gives a
consumer all of this on its own pins (`examples/minimal`).

Two nix-unit facts shape the harness: it only runs attributes whose name
starts with `test` and silently ignores the rest (the harness throws on any other name), and it evaluates on a thread with the
default stack, which segfaults on deep derivations such as `texliveFull`
(the `neusis-test` wrapper raises the stack to the hard limit first).

nix-unit compares plain values, so tests project `config` down to strings,
bools and lists (`pkgNames`, `config.home.file."x".text`,
`builtins.hasAttr`). Derivations are never compared directly.

### 3.5 What each layer gets

| Layer | Test kind | Examples |
|---|---|---|
| `lib/neusisOS.nix` | T0 unit + `expectedError` | `mergeUserConfigs` concatenates per role; `locked` plural regression; `mkNeusisFlake` names homes `alice@fixture`; missing `initialHashedPassword` throws the documented message; Darwin `nixpkgs` override throws; admin gets `wheel`, locked gets `nologin` + `hashedPassword = "!"`; HM wiring present iff registries non-empty |
| `core/schema.nix` | T0 | `hostname`/`username` default to the attr name; wrong types rejected |
| `agnosticModules/*` | T0 on **both** `evalDarwin` and `evalNixos` | tailscale: `launchd.daemons.neusis-tailscale-autoconnect` on Darwin, `systemd.services.…` with `Type = exec` on NixOS, neither leaks to the other; `defaultProfile` assertion; hm-system-init populates `home-manager.users.alice` from `machineToBundlesMap`; kanata / build-client / build-server / secrets likewise |
| `homeModules/*` (41 files) | T0 via `evalHm`, per file, Darwin + Linux pkgs | enable → expected packages and files; disabled → nothing leaks; each `tools.<x>` toggle; option passthrough (`brave.extraExtensions`, git `userName`); `failedAssertions == []` |
| `features/*` | T0 | `nix-settings` sets experimental features; `darwin.defaults` composes without conflicts; `distributed-builds` drops the local host from `nix.buildMachines` given the fixture builders registry; `mac-app-util` imports |
| `machines/*` | T0 invariants + T2 build | hostName / computerName / primaryUser; `home.stateVersion == "25.11"` and `system.stateVersion == 5` (encodes the "do not bump" policy); every registry user has an HM entry; `checks.aarch64-darwin.darwin-<host>` and `home-<user>@<host>` auto-generated from the registry |
| fixture NixOS machine | T0 | the only place `mkNeusisOS` runs end to end: users, groups, HM wiring, password guard |
| `packages/*` | T2 | `checks.<sys>.pkg-<name>` for kalam, kalam-full, gclb, neusis (`buildGoModule` runs `go test` in its check phase, so the CLI is covered by its build) |
| `auto-update/update/promote` | T2 | `checks.<sys>.run-neusis-update-promote`: the promotion rules against a local bare origin in the sandbox — gated candidate, red gates, unsigned and untrusted heads, fast-forward, soak, `DEPLOY_HOLD`, a commit that would unenroll a member |
| `packages/fleet-diff` | T2 | `checks.<sys>.run-fleet-diff`: the comparison on a made-up fleet of bare derivations — a docs-only change, a moved module, a real change, a root in one tree only, `--expect`, `--allow-reorder`, `WORKTREE` with a file git does not know and with a submodule |
| `auto-update/notify` | T2 | `checks.<sys>.run-ci-alert`: `alert.sh`, `neusis-ci-mail` and `neusis-notify` against a local stand-in for GitHub, Postmark and ntfy — a plain call as hosts make it, a held group, escaping, a line with a token, the same and a new break, and the email when the API or the new programs are missing |
| `auto-update/update/check` | T2 | `checks.<sys>.run-neusis-update-check`: the pre-switch check against a local repository — contained, behind, ahead, the testing branch, never pushed, dirty and unknown revisions, the repository out of reach, force-switch |
| `packages/kalam` (kalam-zero) | T0 + T2 | `pkg-kalam-zero.*`: the flavour's overrides of base and its one plugin; `checks.<sys>.run-kalam-zero-headless{,-no-rg}` install `kalam-zero-init`'s `init.lua` as a user would and run every fallback headless, with and without ripgrep; on x86_64-linux `run-kalam-zero-headless-nvim-0_{8,9,10,11}` repeat it on the official Neovim release builds (ADR-0016) |
| `flakeModules.*` | T0 consumer smoke | a nested `mkFlake` importing `self.flakeModules.default` the way `examples/flake-parts-consumer` does; asserts `flake.neusis.lib.neusisOS.mkNeusisFlake` exists and a one-machine registry produces `nixosConfigurations.fixture` |

### 3.6 Conventions

- Test file name: `<file>.test.nix` beside the file. A case is `test-<what>`: nix-unit only
  runs attributes whose name starts with `test`, and the harness throws on any other name so
  a typo cannot silently drop a test.
- A check is named `<kind>-<name>`: `nixos-`, `darwin-`, `home-` and `pkg-` build something,
  `vm-` is a VM test, `stack-` validates a terranix stack, `run-` runs something that passes
  or fails.
- `core/rules.test.nix` holds two rules for the library: a capability has one name, and
  nothing names a lab, host or person of the fleet's.
- One `let cfg = t.eval.home {…}` per scenario; several asserts per scenario
  are fine, one scenario per behaviour.
- Platform-specific expectations go through `pkgs.stdenv.isDarwin` inside
  the test so the same file is valid under `tests.aarch64-darwin` and
  `tests.x86_64-linux`.
- No network, no IFD, no building in T0.
- A test that documents a known failure uses `expectedError` plus a
  `KNOWN BUG, pinned:` comment saying what to assert once fixed, never a
  skip.
- Project to plain values. Submodules fill in `null` siblings
  (launchd `KeepAlive`, `StartCalendarInterval`), DAGs wrap entries in
  `{ after; before; data; }` (`programs.ssh.matchBlocks`), home-manager
  normalises systemd unit values to lists and adds its own packages
  (`man-db`, session vars) and files (`opencode/opencode.json`), nix-darwin
  adds `activate-system` / `nix-daemon` daemons and `root` to
  `trusted-users`, nixpkgs appends `cache.nixos.org` — compare the fields
  you own, not whole attrsets.

## 4. Work scope

Implemented strictly one item at a time; each item ends with its tier
command green before the next starts. Commit per item
(`test(<scope>): …`).

| # | Item | Verify with |
|---|---|---|
| **Phase 0 — harness** | | |
| 0.1 | `modules/tests/harness.nix`: `flake.neusis.lib.tests`, `perSystem.tests` → `flake.tests`, `packages.neusis-test` runner; `modules/tests/_fixtures/`: alice, lab registry, fixture darwin + nixos machines, builders list, minimal base modules; `harness.test.nix` smoke tests | `nix run .#neusis-test` |
| **Phase 1 — lib** | | |
| 1.1 | `tests/lib/neusisOS.test.nix` | T0 |
| 1.2 | `tests/lib/neusis-options.test.nix` | T0 |
| 1.3 | `kalam/lib.test.nix` (pure helpers only) | T0 |
| **Phase 2 — agnosticModules (both platforms)** | | |
| 2.1 | tailscale | T0 |
| 2.2 | hm-system-init | T0 |
| 2.3 | secrets | T0 |
| 2.4 | kanata | T0 |
| 2.5 | build-client, build-server | T0 |
| **Phase 3 — homeModules** | | |
| 3.1 | supercharged-git umbrella + 12 tool files | T0 |
| 3.2 | supercharged-shell umbrella + 9 tool files | T0 |
| 3.3 | terminal-velocity umbrella + 7 tool files | T0 |
| 3.4 | agent-harness | T0 |
| 3.5 | brave, brew-cask, claude-remote, hammerspoon, home-manager, mpd, qmd-reindex, rmpc, secrets | T0 |
| **Phase 4 — features** | | |
| 4.1 | agnostic: nix-settings, nix-pkgs, remote-access, distributed-builds, ank_mesh, cslab_mesh | T0 |
| 4.2 | darwin: system-defaults, nix-homebrew, theme, setup-keyboard, virtualization, defaults | T0 |
| 4.3 | hm: mac-app-util, setup-terminals | T0 |
| 4.4 | flake: agenix-rekey (devShell + rekey wiring present) | T0 |
| **Phase 5 — machines, packages, public API** | | |
| 5.1 | auto-generated `checks` for every darwin/nixos/home config | `nix flake check --no-build`, then `nix build .#checks.aarch64-darwin.darwin-rogue` |
| 5.2 | machine invariant tests (incl. stateVersion policy) | T0 |
| 5.3 | fixture NixOS machine through `mkNeusisFlake` (covered by `tests/lib/neusisOS.test.nix` and `tests/flakeModules.test.nix`) | T0 |
| 5.4 | `checks.pkg-*` for packages | T1, T2 |
| 5.5 | `flakeModules` consumer smoke | T0 |
| **Phase 6 — docs and automation** | | |
| 6.1 | `AGENTS.md` verification ladder → the four tiers; `docs/history/porting.md` entry | — |
| 6.2 | GitHub Actions `tests.yml`: T0 for `x86_64-linux` + T1 on ubuntu; T2 darwin builds optional on a macOS runner | workflow green |
| **Phase 7 — VM tests (section 7)** | | |
| 7.0 | `mkVmTest` in the harness, `_fixtures/vm/` (test-only age identity, encrypted password, SSH keys), `mkNeusisOSModules` in the lib | `nix flake check --no-build --all-systems` |
| 7.1 | `vm-neusis-os`: the fixture machine through `mkNeusisOSModules` — accounts, groups, agenix-seeded password, home-manager activation | `nix build .#checks.aarch64-linux.vm-neusis-os` |
| 7.2 | `vm-tailscale`: daemon, autoconnect unit, profile scripts | T3 |
| 7.3 | `vm-kanata`: service running without a keyboard | T3 |
| 7.4 | `vm-build-cluster`: build-server + build-client nodes, `nix store info` over ssh-ng, a remote build | T3 |
| 7.5 | `vm-home-bundle`: supercharged-git/-shell/terminal-velocity tools rendered and runnable for a user | T3 |
| 7.6 | `vm-packages`: neusis CLI, gclb, kalam run inside a VM | T3 |
| 7.7 | CI: VM tests on the x86_64 runner (KVM), pushes to main | workflow green |
| 7.8 | `vm-auto-update`: comin via `nixosModules.auto-update` against a local bare repo — a signed commit deploys and pings ntfy, an unsigned head is refused, an eval failure is a no-op, a failing switch is logged and alerts ntfy + email (stub servers), the next signed commit deploys | T3 |
| **Phase 8 — deferred** | | |
| 8.0 | **Revisit the VM tests**: the first six prove the tier works; add/modify tests for more behaviours (e.g. tailscale profile switching, kanata remapping with a virtual keyboard, build-cluster with substitutes, home bundles for the other tools, a second NixOS node for hm-system-init across hosts) | T3 |
| 8.1 | `nix-unit` flake input so T0 joins `nix flake check` | — |
| 8.2 | namaka snapshots for generated config files | — |

Size as implemented: 70 test files (220 tests), `harness.nix`, two checks
glue files, one fixtures directory, one CI workflow.

## 5. Decisions log

1. **Layout** — mirror tree `modules/tests/**/<name>.test.nix` (B), per
   Ankur's note on the draft.
2. **Runner** — nix-unit from nixpkgs, no new flake input; `nix run
   .#neusis-test` wrapper.
3. **Depth for homeModules** — eval-only; the two real machines plus the
   auto-generated `checks` are the build tests.
4. **VM tests** — first skipped, then added as Phase 7 (section 7) once
   the suite had found and fixed the NixOS-side bugs.
5. **CI** — yes, in this effort (Phase 6.2).

## 6. Findings (2026-10-06)

The first run of the suite found the issues below. All of them were fixed
the same day (commits on `main` after `27b0358`), and the tests that had
pinned them with `expectedError` now assert the fixed behaviour.

| Where | What the suite found | Resolution |
|---|---|---|
| `kanata/kanata.nix` | Did not evaluate on NixOS: the Darwin block was gated with `lib.mkIf pkgs.stdenv.isDarwin`, which still registers `launchd` / `system.activationScripts.preActivation` on Linux; the Linux forwarding to `services.kanata` was commented out. | Dispatch on `options ? launchd` / `options ? systemd` like tailscale.nix; Linux forwarding restored and tested. |
| `builds/server.nix` | Did not evaluate on NixOS, even disabled: `users.knownUsers` (Darwin-only) under `mkIf pkgs.stdenv.isDarwin`. | Same dispatch; NixOS system user tested. |
| `terminal-velocity/sesh.nix` | `tools.sesh` without `tools.tmux` tripped home-manager's `programs.fzf.tmux.enableShellIntegration` assertion. | sesh.nix sets it itself. |
| `secrets/home.nix` | Importing without enabling failed: agenix-rekey's HM module asserts `age.rekey.masterIdentities` once loaded. | Import means enable: `enable` defaults to `true`; `false` is rejected with a neusis assertion. |
| `features/hm/setup-terminals.nix` | Read `./wezterm.lua`, `./gclb.py`, `./zellij*.kdl` that were never ported; unused since terminal-velocity. | Removed. |
| `registry/users/{all,cslab,cslab_karkinos}.nix` | Stale `self.registry` / `self.lib` / `self.users` paths; `cslab_karkinos.nix` defined `cslab` a second time; `all` omitted `kumaranklab`. | Paths fixed, karkinos has its own key, `all` merges every lab. |
| `packages/kalam` | `kalam-py` could not evaluate on Darwin (Wayland `badPlatforms`), breaking `nix flake check`. | `py` and `v2` flavours removed; `kalam` and `kalam-full` remain. |
| `supercharged-git/multi-account.nix` | home-manager 26.05 deprecation warnings: `programs.ssh.matchBlocks` → `settings`, legacy `Host *` defaults. | Ported to `programs.ssh.settings`; `enableDefaultConfig = mkDefault false`. The suite now runs warning-free. |
| `examples/{external-flake,flake-parts-consumer}` | Used the pre-refactor API (`userConfig`, `homeManager`, `neusisOS.homeModules`, `self.flake.neusis`), referenced files that did not exist, and the flake-parts one imported `flakeModules.lib` which lacks the integration modules `mkNeusisOS` needs. | Rewritten against `userRegistries` / `machineToBundlesMap` / `flakeModules.default` with placeholder key and secret; both evaluate (`nix eval .#nixosConfigurations.myhost…` in each directory). |

## 7. VM tests (T3)

### 7.1 What they are for

T0 proves a module *evaluates* to the right configuration. T3 proves the
configuration *works*: systemd units start, agenix decrypts, home-manager
activates, a client can really reach a build server over SSH, a binary
runs. They are NixOS-only (`pkgs.testers.runNixOSTest`); nix-darwin has no
VM story, so the Darwin hosts are covered by T2 builds and by exercising
the same agnostic modules on their NixOS side here.

### 7.2 Where they run

- **On the lab builders (preferred)**: `spirit` and `oppy` (anklab
  builders registry; NixOS, 384 cores each, `/dev/kvm`, `kvm` +
  `nixos-test` features, x86_64 only since 2026-11-16; aarch64-linux builds go
  to curiosity, then ghost001, neither offering `kvm`) run the tests under KVM:
  `nix build .#checks.x86_64-linux.vm-<name>` from a host whose applied
  config lists them. Measured test-script times: neusis-os ~100 s under
  emulation vs kanata 33 s, home-bundle 24 s, packages 36 s under KVM; the
  wall-clock is dominated by fetching the x86_64 closure the first time.
  Until a host has applied the registry, the same builders can be used
  with an explicit `--builders 'ssh-ng://ank@spirit x86_64-linux
  /etc/nix/remote-build-key 300 10 big-parallel,benchmark,kvm,nixos-test - <base64 host key>'`
  (trusted users only). The shared build key
  (`fleet/secrets/common/remote-build.pub`) must be in `ank`'s
  `authorized_keys` on each builder.
- **Locally from a Mac without them**: there is no local Linux builder
  any more (`neusis.builds.linux-builder` exists but rogue stopped
  importing it on 2026-10-17 — the VM reserved 24 GB). `nix.linux-builder`
  can be re-enabled per host for offline work; inside that VM QEMU falls
  back to software emulation (minutes per test).
- **CI**: GitHub's ubuntu runners have KVM, so `checks.x86_64-linux.vm-*`
  run at native speed there (Phase 7.7, pushes to `main` only).
- `nix flake check --no-build --all-systems` evaluates every VM test
  derivation (cheap) without running it.

### 7.3 Layout and helpers

A VM test is `<name>.vm.nix` beside its capability and sets
`perSystem.checks."vm-<name>"`, on Linux only, with the perSystem argument `vmTest`: it
passes everything to `runNixOSTest` and prefixes the name with `neusis-`.
`fixtures.vmNode` is the base for login hosts (agenix + openssh + zsh + the test age
identity), and `modules/testing/_fixtures/vm/` holds that TEST-ONLY identity, an encrypted
password and SSH keys (README inside). `neusis.lib.modules.system <machine>` is exactly the
module list the builders use, so `vm-neusis-os` boots the full machine configuration rather
than an approximation.

Conventions: the test script asserts observable state (`systemctl`,
files, command output), never Nix values; nodes avoid
`neusis.nix.enable` (the test framework pins `nixpkgs.pkgs`, and
overlays would conflict); heavy closures (texlive, browsers, the
agent CLIs) stay out of VM nodes — the eval tests already cover their
wiring.

### 7.4 What the VM tests found

- `age.identityPaths = [ ./key ]` renders as a subpath of the flake's
  source store path, which a VM node's closure does not contain; agenix
  then finds "no readable identities". Interpolate the file
  (`"${./key}"`) so it becomes its own store path (fixture `vmNode`).
- Role groups such as `docker` are dropped silently on hosts where the
  group does not exist (NixOS warns), so account tests assert on `wheel`
  only.
- `nix store info --store ssh-ng://…` does not read the machines file;
  the key has to be named in the URI (`?ssh-key=`). Builds do get it from
  `nix.buildMachines`.
- The Nix sandbox hostname is always `localhost`; a remote build proves
  itself through `--max-jobs 0` succeeding, not through output content.
- `--builders ''` inside a Nix indented string ends the string — use
  `\"\"`.
- A `grep -q … $(…)` whose inner command matches nothing reads stdin and
  hangs the test forever (the driver never closes stdin). Extract first,
  assert non-empty, then grep the file.
- home-manager 26.05 wires delta through `interactive.diffFilter` and
  per-command `[pager]` entries, not `core.pager`.

### 7.5 Cold stores and import-from-derivation

stylix evaluates its colour scheme through import-from-derivation of
`pkgs.base16-schemes`, an aarch64-darwin derivation for the Darwin hosts.
Two consequences, both only visible on a store that has never built it
(CI runners; a fresh machine):

- `nix flake check --no-build` validates `darwinConfigurations.<host>.system`
  on every runner and refuses to build any IFD input, so on a cold store it
  fails with "path … is not valid" — first for stylix's `base16-schemes`,
  then for agenix-rekey's per-host rekeyed directories, and so on. Treat it
  as a warm-store command (the hosts). CI instantiates `checks.<system>`
  with `nix eval` instead, which realises IFD inputs as it goes and still
  builds no check; on Linux the Darwin checks cannot be instantiated at all
  (aarch64-darwin IFD), so the macOS job does those. The same applies in
  the other direction since ghost001 (aarch64-linux) joined: from a Mac,
  `nix flake check --no-build` fails on `nixos-ghost001` with "path …-ank
  is not valid" (agenix-rekey's home rekeyed dir, a Linux IFD it won't
  build), while `nix eval .#checks.aarch64-linux.nixos-ghost001.drvPath`
  — and the `home-ank@ghost001` / `stack-*` checks — instantiate
  fine through the Linux builders. Use `nix eval` for the Linux hosts.
- `builtins.readFile` of a derivation output inside a test is also IFD;
  prefer attributes that carry the content (`writeText`'s `.text`).

CI layout that follows from this: the ubuntu jobs run T0 for both test
sets (pure evaluation), `nix eval` of the Linux checks, the Linux package
builds and the six VM tests under KVM; the `macos-latest` job runs T0
natively, `nix eval` of the Darwin checks and the Darwin package builds.
Darwin *system* builds stay on the hosts.

