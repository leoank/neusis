# Cleanup plan: the library and the fleet come apart

Status: draft for Ank's review, 2026-12-22. Written by agent:claude in
[[AGS-20261222-qh4k6s]] from the request in `docs/cleanup.md`. Nothing in it is
implemented. It is addressed to the agent who will implement it.

## 1. What this is

A critical review of neusis as it stands, the design it should move to, and the order of
work to get there without changing any machine on the way. The outcome is two
repositories:

- **neusis** (public, this repo) becomes a library: modules, a typed schema for labs,
  builders, the CLI, tests. It names no lab, host or person.
- **rebelfleet** (`leoank/rebelfleet`, private) holds Ank's fleet: three labs, their
  machines, his homes, secrets, cloud stacks, deploy branches, and a notebook of its own.
  It consumes neusis as any other lab's repo would, which is the test that the library
  works.

Read sections 2 to 4 before touching anything. Section 5 is the work, in phases; each
phase ends with a check that must pass before the next starts.

### Rules for the implementer

- Follow `AGENTS.md` and the yajna skill: a session page per task, a `PHS` page per phase
  below (create them once Ank has approved this document, not before), experiments
  before the steps that rest on them, commits only when asked, one concern per commit.
- You never switch a machine, rekey a secret, apply a cloud stack, change a repository's
  visibility or delete a remote branch. Those are Ank's. Prepare the change, say what to
  run, and wait.
- Every step in phases 1 to 4 must leave all machines and homes unchanged. That is
  checked, not argued: see *The derivation comparison* in section 4.9. If a step cannot
  be made equal, stop and say why before committing it.
- The number of nix-unit cases (474 today, in 114 files) may only fall with a stated
  reason per removed case. Record the count at the start and end of each phase.
- Ank keeps committing to `main` while this runs. Work in small phases on a
  `yajna worktree PRJ-0001 <topic>` branch, rebase often, and do the file moves of phase 4
  in short windows he has agreed to.

## 2. Decisions already made

Ank made these on 2026-12-22 in the session above. Record them as ADRs in phase 0, with
status `accepted`.

| # | Decision | Ank's words or choice |
|---|----------|----------------------|
| D1 | Names may break freely. No compatibility aliases. | "do 1, break freely" |
| D2 | The fleet moves to `leoank/rebelfleet`; neusis stays as the library. | "Two repositories"; "try to migrate my current fleet into a new repo under my username called rebelfleet" |
| D3 | rebelfleet's existing `master` (a 2024 devenv flake) becomes branch `v1`; the fleet starts on a fresh `main` with no carried history; the repo becomes private. | "do 1, also make the repo private" |
| D4 | A lab owns its resources. anklab, cslab and lmb are separate labs. | "Several labs in this repo" |
| D5 | Deploy groups belong to a lab; branches are `deploy/<lab>/<group>`. | "Per lab" |
| D6 | The library is laid out by capability, tests beside the code. | "By capability" |
| D7 | The builders import every neusis module; a machine file enables what it uses. | "Import all, enable to use" |
| D8 | rebelfleet gets its own yajna project notebook; neusis's `notes/` stay as history and carry on for library work. | "rebelfleet gets its own" |
| D9 | Removed from neusis: `old_modules/`, `templates/`, dead code and parked modules; finished specs move to `docs/history/`. | all four ticked |
| D10 | `old_modules/` goes only after every capability a future server like oppy, spirit or karkinos needs has been ported. | "I don't want to redo the work to arrive at the same configs" |
| D11 | Server capabilities are ported from `carpenter-shen-lab/neusis` first (it is what runs on those servers today), from `old_modules/` where the lab repo has nothing. | "Lab repo first" |
| D12 | The fleet's CI gates run on self-hosted runners. | "Self-hosted runners" |

Decisions this document makes, for Ank to accept or change at review, are marked
*(proposed)* where they appear in section 4 and listed in appendix E. Record them as
`proposed`.

## 3. The review

### 3.1 Evidence

Three experiments were run for this plan, each with a script and a recorded run:

| Experiment | Finding |
|------------|---------|
| [[EXP-20261222-qkqyyn]] | `_class` is a module argument on NixOS, nix-darwin and home-manager 26.11 (`nixos`, `darwin`, `homeManager`), and `imports` may depend on it. A module can import its own platform dependency. |
| [[EXP-20261222-qmvy51]] | The flake's source path reaches no machine or home. A docs-only change and a moved module file leave the `drvPath` of all 13 roots identical (68,155 derivations); a real change is caught and located. About one minute per comparison. |
| [[EXP-20261222-r735pr]] | On NixOS, all 12 neusis system modules plus home-manager, agenix and comin change nothing when imported and not enabled. Exceptions: `tailscale` changes a darwin system on import (a bug), agenix-rekey asserts a master identity on import, home `secrets` is on by default, and an umbrella cannot be imported beside its separately exported tools. |

Four read-only audits (docs against code, the home-manager layer, the consumer surface
and tooling, `old_modules/`) supplied the rest. Their findings are folded into the lists
below and the appendices.

### 3.2 What still makes sense

Keep these; the plan builds on them.

- **flake-parts with import-tree and flake-file.** Adding a file adds a module, and an
  input is declared beside the code that needs it. ADR-0002's reasoning holds.
- **A typed `flake.neusis` schema** (ADR-0003). It is why many files can write one tree.
- **Modules take data as options and do nothing until enabled** (ADR-0005, first half).
  Experiment 3 shows it is nearly true already.
- **agenix-rekey, deploy groups with signed branches, the test ladder, terranix
  modules, the notebook and ADRs.** None of these is the problem.
- **A user picks bundles per host.** The mechanism is right; only its names are odd.

### 3.3 What does not

F1. **The tree uses the dendritic mechanism without the dendritic idea.** Files are
auto-imported, but sorted by output kind: `agnosticModules/`, `homeModules/`,
`features/<platform>/`, `registry/<kind>/`, `lib/`, `packages/`, and a mirrored
`tests/`. Auto-update lives in ten places: `agnosticModules/auto-update.nix`,
`features/agnostic/auto-update.nix`, `lib/auto-update.nix`,
`registry/deploy-groups/anklab.nix`, `registry/signers/anklab.nix`,
`homeModules/home-update.nix`, `homeModules/_home-follow/`, three packages, and six test
directories. ADR-0002 says "file and directory names carry no meaning", yet the tests
mirror them. The one file written the dendritic way, `users/ank/services/sandhi.nix`
(home bundles, a NixOS feature and a darwin feature for one capability), sits in a
user's directory and defines system features there.

F2. **`features/` is three things under one name.**
- Generic presets anyone could use: `nix-settings`, `nix-pkgs`, `remote-access`,
  `system-defaults`, `linux-builder`, `oci-guest`.
- Ank's wiring, with secret paths and lab names written in: `anklab_mesh`, `ank_mesh`,
  `cslab_mesh`, `distributed-builds`, `auto-update`, `saarthi-hub`, `nitya-*`,
  `leoank-peer-relay`, `metrics-hub*`.
- Plain flake-parts modules that are not features: everything in `features/flake/`.
  The schema declares `features.flake` and the CLI scaffolds into it, but nothing writes
  or reads it.

Features are also keyed by platform (`features.agnostic`, `.nixos`, `.darwin`, `.hm`),
which repeats what `nixosModules` and `darwinModules` already say.

F3. **Every machine imports three things per capability and repeats the same blocks.**
For auto-update: `inputs.comin.nixosModules.comin`, `self.nixosModules.auto-update`,
`self.neusis.features.agnostic.auto-update`. ghost001 has 30 import lines. ADR-0004
forced the first import onto the machine; experiment 1 shows it no longer has to be
there. Each machine also repeats `modulesSpecialArgs = { inherit (self) inputs outputs; }`,
`userRegistries`, and a twelve-line secrets block with the same master identity (copied
again in `users/ank/hosts/cslab.nix`).

F4. **The registry is kind first, with the lab as a leaf.** A machine is defined in
`flake.neusis.machines`, listed again in `registry.machines.anklab.{nixos,darwin,homes}`
(a list that encodes what `system` mostly says already), again in
`registry.deployGroups.anklab.<group>.machines`, and its facts are retyped in
`registry.builders.anklab` (the host keys of spirit and oppy appear as literals in two
files). The name `anklab` is written into two features, two CI workflows and the CLI.
`registry.users.{cslab,cslab_karkinos,all}` are used by nothing. User roles are
`listOf attrs` because the natural type broke (a comment in `neusis-options.nix` tells
the story).

F5. **Library and fleet are mixed, in both directions.**
- Library modules carry Ank's defaults: `agent-harness/AGENTS.md` (his own guidelines)
  is the default `agentsMd`; `brave.nix` lists his extensions; `home-update` and
  `proot-home` default to `github:leoank/neusis`; home `secrets.nix` defaults its
  storage directory into neusis's own source, which the system module refuses to do for
  exactly that reason.
- Fleet code defines library-shaped things: `users/ank/host.nix` declares options,
  `users/ank/services/tailnet-admin.nix` is 332 lines of three shell programs.

F6. **The consumer surface is not what a consumer gets.** `flakeModules.default` is a
hand-kept list of paths. Files in it are evaluated in the consumer's flake, so `self`
and `inputs` there are the consumer's; everything else is reached as
`inputs.neusis.<output>` and sees neusis's. `lib/neusisOS.nix` therefore behaves
differently in the two modes. Several home modules read
`outputs.packages.<system>.gclb` from specialArgs, which a consumer's outputs lack. The
test harness evaluates with neusis's own `self`, so no test can see any of this. Both
`examples/` fail to evaluate today (stale lock; removed home-manager options) and
nothing checks them. `flakeModules.agenix` and `.terranix` need flake-file, so the plain
flake-parts consumer the README promises cannot use them. No real consumer exists:
`carpenter-shen-lab/neusis` is still its own v1 flake.

F7. **Two ways to reach flake-level things.** About 36 files close over the
flake-parts `self`, 16 read `inputs` from specialArgs, 3 read `outputs`, and seven mix
them in one file. `users/ank/dev/yajna.nix` and `users/ank/hosts/rogue.nix` reach the
same input both ways.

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

F9. **Option names follow no rule.** `neusis.service.secrets` (home) against
`neusis.services.secrets` (system); `neusis.services.mail-sync` against
`neusis.home-update`, `neusis.mpd`, `neusis.deskflow`, all of which run a service.

F10. **`tailscale` acts on darwin without being enabled** (experiment 3), against
ADR-0005, and no test pins it.

F11. **The docs describe several repos, none of them this one.** Five partial accounts
of the layout (`AGENTS.md`, `docs/overview.md`, `modules/README.md`, `README.md`,
`docs/architecture.md`). `AGENTS.md` names three directories that do not exist
(`nixosModules/`, `darwinModules/`, `shells/`), a dev shell with tools it does not have,
and `/etc/nix/machines` where the builders now live in `/etc/nix/builders`.
`docs/overview.md`, which `AGENTS.md` says to read first, is wrong about option files
and outputs. Finished specs still read as plans. The site's navigation stops at
ADR-0018. Appendix D has the list per document.

F12. **`old_modules/` is 681 files and 6.9 MB that no code references**, and it owns the
repo's only git submodule. But it, with the lab's repo, is the only record of how a
multi-GPU lab server is configured: GPU drivers, ZFS, disk layouts, shared data
directories, lab users. None of that was ported, because v2's NixOS machines are a small
cloud VM and a laptop.

### 3.4 The questions in the request, answered

- **Does the dendritic flake make sense?** The mechanism does. The organising idea was
  never adopted, and adopting it (one directory per capability) is the largest single
  improvement for a developer.
- **Do the folders make sense?** No: they answer "what kind of output is this?", when
  the question a change asks is "where is everything about tailscale?".
- **Why features and agnostic modules?** Agnostic modules exist because one module had
  to serve two platforms and could not choose its imports; `_class` removes the reason
  for the separate name and for the machine-side import. Features exist to keep
  opinions and secrets out of reusable modules; that need is real, but most features are
  a lab's data written as code. Once the lab is data the modules can read, they
  disappear.
- **Why is the registry not namespaced by lab?** History: it grew one registry at a
  time. It should be, and the lab should own machines, roles, deploy groups, signers,
  builders, tailnets and secrets.
- **Unifying things.** Three: the lab is data and modules default from it (section
  4.4); one module per capability, inert until enabled, present everywhere (4.3); and
  one proof for every refactor step, derivation equality (4.9).

## 4. Target design

### 4.1 Two repositories

| Lives in neusis (library) | Lives in rebelfleet (fleet) |
|---------------------------|-----------------------------|
| The schema (`flake.neusis.labs`, `users`) and builders | The labs anklab, cslab, lmb: their data and machines |
| Every capability module, for systems and homes | `users/ank`: bundles, per-host homes, keys, personal defaults |
| Lib helpers, neusis-built packages, kalam | Fleet-only modules: saarthi-hub, nitya, sandhi wiring, leoank peer relay |
| terranix modules, OCI base image builder | The terranix stacks and their encrypted state |
| The CLI and its scaffolds | Secrets (`.age` sources, rekeyed files, bootstrap keys) |
| Test harness, fixtures, VM tests, the comparison tool | `deploy/<lab>/<group>` and `testing-<host>` branches, gates and promotion workflows |
| Library docs, library ADRs, tutorials | Fleet runbooks and ADRs, the fleet's notebook |
| Two example consumers, evaluated in CI | |

The rule that decides a doubtful case: **the library names no lab, host, person or
repository URL.** A module that only wires another flake's module to a lab's secrets is
fleet. A module with a personal default keeps the option and loses the default.

### 4.2 Schema

```nix
flake.neusis = {
  # A person. Belongs to no lab; labs give roles by name.
  users.<name> = {
    username;                 # default: the attribute name
    fullName; shell; sshKeys;
    bundles.<bundle> = <home module>;      # was hmBundles
    homes.<host> = [ <home module> … ];    # was neusisOS.machineToBundlesMap
  };

  labs.<lab> = {
    repo.url;                              # what this lab's followers pull
    users = { admins = [ "ank" ]; regulars = [ ]; guests = [ ]; locked = [ ]; };
    secrets = {                            # null: the lab has none
      masterIdentities; rekeyedDir; initialHashedPassword;
    };
    signers = [ { principal; key; } ];
    deployGroups.<group> = { after; soakHours; pollPeriod; ci; branch; };
                                           # branch defaults to deploy/<lab>/<group>
    notify = { environmentFile; emailFrom; emailTo; ntfyUrl; };
    builds = { keyFile; publicKeyFile; from = [ "<lab>" … ]; };
                                           # from: whose builders this lab's machines use
    tailnets.<name> = { authKeyFile; clientIdFile; clientSecretFile; org; default; … };
    homeStateVersion;                      # no library default; stated once per lab

    machines.<host> = {
      system;
      manage = "system" | "homes";         # homes: only users' homes are built
      hostPubkey; computerName; primaryUser; nixpkgs;
      deployGroup = null | "<group>";
      ci = true;                           # false: was notInCi
      builder = null | { hostName; sshUser; maxJobs; speedFactor;
                         supportedFeatures; mandatoryFeatures; clients; };
      users = null | { admins; … };        # null: the lab's
      module = <system module>;
      specialArgs = { };
    };
  };

  # Derived and read-only: every lab's machines, each with `lab` and `name` added.
  # Hostnames are unique across labs (asserted).
  machines.<host>;
};
```

What this removes: the three machine registries (a machine is NixOS or darwin by its
`system`, home-only by `manage`), the builders registry (a builder is a machine with a
`builder` entry, so its host key is written once), the member lists of deploy groups (a
machine names its group), per-machine `userRegistries`, the `neusisOS` level inside a
user, and `registry.users.all`.

A lab field exists only when a module reads it. Add none on speculation; the list above
is what today's features need.

Home configurations: `homeConfigurations."<user>@<host>"` exists for every user with a
`homes.<host>` entry, on any machine of any lab. On a `manage = "system"` machine the
same modules are also wired into the system for the lab's users, as now.

### 4.3 Modules

Six rules. Each has a check.

| Rule | Check |
|------|-------|
| M1. One capability has one directory, one option namespace `neusis.<capability>`, and one export name, all the same word. System and home parts share the namespace. *(P1: proposed. It drops the `neusis.services.` level, because every attempt at a rule for it needed judgement.)* | A test compares each export's declared options with its name. |
| M2. A module declares `enable`, default false, and changes nothing until it is set. | The inert test (4.9). |
| M3. A system module chooses its platform parts from `_class`, and imports the upstream module it sits on itself (`inputs.comin."${_class}Modules".comin`). No `options ? systemd`. *(Supersedes ADR-0004.)* | No machine file imports an upstream module that a neusis module needs. |
| M4. A module takes its data as options. An option's default may read `config.neusis.lab` and `config.neusis.host` (4.4). It never reads a lab by name. | grep: no `neusis.labs.<literal>` under `modules/`. |
| M5. A library module reaches neusis's own packages, lib and sibling modules through the flake-parts closure it is defined in, never through `inputs` or `outputs` specialArgs. The builders stop passing `outputs`. | The consumer examples evaluate (4.8). |
| M6. No lab, host, person or repository URL. | A grep test with the fleet's names, kept in the fleet-free tree. |

Consequences:

- `flake.neusis.features` goes. A generic preset becomes an ordinary module with an
  `enable` (`neusis.nix`, `neusis.remote-access`, `neusis.darwin-defaults`,
  `neusis.homebrew`, `neusis.linux-builder`, `neusis.cloud.oci-guest`). A lab-wiring
  feature becomes option defaults read from the lab (4.4). What is left is fleet code.
- `agnosticModules` and `re-export-all.nix` stay as a mechanism, renamed
  `systemModules`: a module written once is exported under `nixosModules` and
  `darwinModules`. A module for one platform declares `_class` so importing it into the
  other fails with a clear message.
- The 28 separately exported tools are no longer exported. Each umbrella keeps its
  `tools.<tool>.enable` options.
- `nixosModules.default`, `darwinModules.default` and `homeModules.default` hold every
  neusis module of that class that passes the inert test. The builders import them (D7).
  A third-party module that acts on import (mac-app-util's) is wrapped in a neusis
  module that is not in `default` and is imported by name.
- agenix-rekey is imported by the builders when the lab declares `secrets`, and not
  otherwise, because it asserts on import (experiment 3).

### 4.4 The lab as context

The builders add one small module to every system and every home they build. It sets two
read-only options: `neusis.host` (the machine's entry: name, lab, system, public key,
deploy group, primary user) and `neusis.lab` (the lab's entry, with `builders` resolved
across `builds.from`). Both default to null, so a module still evaluates alone in a
test.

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

Home-manager is told the host for the first time, so `users/ank/host.nix`'s
`ank.host.name`, set by hand in five host bundles, comes from `neusis.host.name`.

### 4.5 Builders and outputs

- Declaring `flake.neusis.labs` is enough. The core module produces
  `nixosConfigurations`, `darwinConfigurations`, `homeConfigurations` and the checks
  `nixos-<host>`, `darwin-<host>`, `home-<user>@<host>` (minus machines with
  `ci = false`). `modules/deploy.nix` and `tests/machines/checks.nix` fold into it.
- One internal `mkSystem`, used for both platforms. `mkSystemModules` stays public
  for VM tests. The aliases and parity arguments go.
- `flake.neusis.modules.{nixos,darwin,home}`: lists a consumer adds to what the builders
  import everywhere. rebelfleet puts its fleet-only modules there.
- Modules get no `inputs` or `outputs` specialArgs from the builders *(P2: proposed)*.
  Everything under `modules/` in either repo is a flake-parts file and closes over its
  own `self` and `inputs`. The one reader of the specialArg that is data, not plumbing
  (`nix-settings` builds the registry from every input), takes the inputs as an option
  the builders fill with the consumer's.

### 4.6 Layout of the library

```
modules/
  flake/          this repo's own plumbing: dendritic, nixpkgs, overlays, dev shell
  core/           schema, builders, context, accounts, home wiring, flakeModules
  <capability>/   everything about one capability
  testing/        harness, fixtures, the inert test, the comparison tool's package
cli/  docs/  examples/  notes/  scripts/
```

A capability directory holds whatever it has of: the system module, the home module,
lib helpers, packages, data files (in `_` directories), `<name>.test.nix` beside each
source file, `<name>.vm.nix` for a VM test. `modules/tests/` goes; `_fixtures` and the
harness move to `testing/`. `_` keeps one meaning, "not a module: data or a helper".
Nothing is parked in the tree; git history parks.

The capabilities, from today's files (appendix A has the file-by-file map):

`auto-update` (with home-update, the follower, promote, switch-check, notify),
`builds` (client, server, linux-builder), `cache` (attic), `secrets`, `signing`,
`tailscale`, `kanata`, `smb-mount`, `disk-alert`, `cloudflare-tunnel`, `remote-access`,
`nix`, `homebrew`, `darwin-defaults`, `cloud` (terranix modules, oci-guest, images),
`metrics`, `proot-home`, `supercharged-shell`, `supercharged-git` (with gclb),
`terminal-velocity`, `agent-harness`, `brave`, `brew-cask`, `deskflow`, `hammerspoon`,
`mpd`, `rmpc`, `mac-app-util`, `mail-sync`, `qmd-reindex`, `kalam`, `cli`, and the server
capabilities of phase 5.

### 4.7 Layout of rebelfleet

Start it with `neusis init`, so the scaffold is what a new lab would get.

```
modules/
  flake/                    dendritic, inputs, dev shell
  labs/anklab/              lab.nix, machines/{rogue,ghost001,curiosity}.nix, _curiosity/
  labs/cslab/  labs/lmb/    lab.nix (home-only machines, their builder entries)
  users/ank/                as now
  fleet/                    saarthi-hub, nitya, sandhi, leoank-peer-relay, metrics wiring
  infra/                    the four terranix stacks
secrets/  infra/<stack>/terraform.tfstate  docs/  notes/  .github/workflows/
```

Lab membership: rogue, ghost001 and curiosity in anklab; oppy, spirit and karkinos in
cslab, `manage = "homes"`, with their builder entries; lgspark1, 3, 4 and 5 in lmb,
likewise. anklab's `builds.from` names all three, and the sparks keep
`clients = [ "rogue" ]`. cslab and lmb each get the deploy group their homes follow.

### 4.8 The consumer surface

A flakeModule that a consumer imports is evaluated in the consumer's flake. Today that
is an accident of which files are on a list. Make it a rule *(P3: proposed)*:

- `flakeModules.default` is the schema and the builders. Its files take the neusis flake
  as an argument (`import ./_build.nix { neusis = self; }`), so there are two clearly
  named sources: `neusis` for the library's own modules, packages and the upstream
  inputs its modules were written against (comin, agenix, agenix-rekey); and the
  consumer's `inputs` for the three pins a consumer must own: nixpkgs, home-manager and
  nix-darwin.
- Everything else is reached as `inputs.neusis.<output>` and is evaluated in neusis.
- `flakeModules.agenix` and `.terranix` are rewritten the same way, with their
  `flake-file.inputs` in a separate file, so a plain flake-parts consumer can use them.
- `examples/minimal` (one NixOS host, plain flake-parts) and `examples/lab-server`
  (phase 5) are evaluated by a check on every commit, with `neusis` overridden to the
  working tree and their other inputs following neusis's lock. The bot that moves pins
  covers them.

### 4.9 Tests and the proof of "nothing changed"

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

**The inert test.** For each class, the fixture with `<class>Modules.default` imported
has the same root derivation as the bare fixture. This is experiment 3's script as a
nix-unit test, comparing `drvPath` strings. It replaces the per-module "off by default"
tests that compare a chosen value.

**The ladder** stays T0 to T4. Tests sit beside their sources and the harness finds
them as now, through import-tree.

### 4.10 The contract others read

Appendix B lists every name outside `modules/` that reads a flake attribute or a path:
the CLI, six workflows, the docs site's generator on `gh-pages`, the bot that moves
pins. A phase that changes a name changes its readers in the same phase. Three are easy
to miss:

- Released CLI binaries fetch `cli/internal/tmpl/files/**` and
  `cli/internal/schema/files/schema.json` from `main`. Changing the scaffold changes
  what old binaries generate. Change them with a CLI release.
- The `gh-pages` generator reads `modules/lib/neusis-options.nix` by path,
  `neusis.templates`, and `neusis.homeModules` and `darwinModules`.
- The check names `nixos-<host>`, `darwin-<host>` and `home-<user>@<host>` are a
  contract between the builders and the gates. Keep them.

### 4.11 Docs

One description of the layout, in `docs/architecture.md`. `AGENTS.md` keeps a short
map and the commands, each verified against the tree. `docs/overview.md` and
`modules/README.md` are merged into the architecture and removed. Appendix D gives the
disposition of every document.

## 5. The work

Each phase: goal, steps, and the check. "Compare" means
`nix run .#fleet-diff -- <the phase's base commit> WORKTREE` reporting all roots equal.
"T0" is `nix run .#neusis-test` for both test systems, "T1" is
`nix flake check --no-build --all-systems`.

### Phase 0: ground

Goal: the decisions are on record and the proof tool is in the tree.

1. Write the ADRs of appendix E and their README rows, each with the status the
   appendix gives: `accepted` for what Ank decided, `proposed` for what this document
   proposes.
2. Promote the comparison tool to a package with a test of its own (the three cases of
   [[RUN-20261222-qn161j]]: a docs change, a moved file, an added package), with the two
   fixes of 4.9.
3. Record the baseline: the 13 roots' `drvPath`s from an export of the starting commit,
   and the nix-unit case count.
4. Create the `PHS` pages for phases 1 to 8 and list them on the project page.

Check: `fleet-diff HEAD WORKTREE` equal; T0 and T1 pass; `yajna validate`.

### Phase 1: dead weight

Goal: nothing unused is left, and nothing changes.

1. Remove `lib/utils.nix` (the examples and one CLI template call `helloWorld`; change
   them), the user-builder aliases, `homeModules/claude-remote.nix`,
   `homeModules/_msgvault-sync.nix` and the comments that mention it,
   `registry/users/{cslab,cslab_karkinos,all}.nix`, the `features.flake` option and its
   CLI template, `scripts/anywhere.py`, `docs/index.md`, the two `.keep` files.
2. Remove `templates/` and `modules/templates.nix`. The site's generator reads
   `neusis.templates`: change it on `gh-pages` in the same phase.
3. Move the finished specs to `docs/history/` with a status line each (appendix D).
   Before moving `cloud-terranix-plan.md`, fold its IAM policy and image-bake sections
   into `docs/cloud/tutorial.md`, which depends on them. Repoint the code comments that
   cite a moved file. `docs/porting.md` is cited from about twenty places; move it last.
4. Fix `tailscale` on darwin so that importing it changes nothing (F10). Find the cause
   first; add the darwin case to its test.

`old_modules/` is not touched here (D10).

Check: compare equal, except step 4 if rogue's system changes, which must then be
explained line by line from the tool's output; T0, T1; case count with reasons.

### Phase 2: modules made uniform

Goal: rules M1 to M5 hold, and machine files hold no neusis imports.

One capability per commit. For each: convert platform dispatch to `_class`; let the
module import its upstream module; rename its namespace to `neusis.<capability>`; give
a config-only feature an `enable`; move tests to match; then drop the corresponding
imports from the machine files.

1. System modules, one at a time, starting with `disk-alert` (smallest) and ending with
   `auto-update` and `tailscale`.
2. Generic features into modules with an `enable` (list in 4.3). `darwin.defaults`, the
   aggregator, goes; rogue enables each.
3. Home modules: `secrets` gets an ordinary `enable` (rebelfleet's bundles set it);
   merge the option declarations the system and home `secrets` and `signing` share;
   stop exporting tools apart from umbrellas; `terminal-velocity` gets an umbrella
   `enable`.
4. Add `<class>Modules.default` and the inert test. Make the builders import the
   default sets. Remove the remaining neusis imports from machines and bundles.
5. Replace specialArg `inputs` and `outputs` with closures everywhere (M5); stop
   passing `outputs`; drop `modulesSpecialArgs` from machines.

The lab-wiring features stay as they are until phase 3; they only lose their imports of
upstream modules.

Check after every commit: compare equal; T0. At the end: T1; the inert test passes for
all three classes; no machine file imports `self.nixosModules.*`,
`self.darwinModules.*` or an upstream module a neusis module needs.

### Phase 3: labs

Goal: the schema of 4.2, the context of 4.4, and no feature left.

1. Add `flake.neusis.labs` and the derived `machines`. Fill anklab, cslab and lmb from
   today's registries, machine files and builder list. Keep
   `branch = "deploy/<group>"` set explicitly on anklab's groups: the branch names
   change at cutover, not here.
2. Rewrite the builders on the new schema (4.5): outputs and checks generated from the
   labs; one `mkSystem`; the context module.
3. Move each lab-wiring feature into defaults (table in 4.4), one capability per
   commit, deleting the feature and its imports. Move the secret paths they declared
   into the lab entry.
4. Flatten users: `bundles`, `homes`; roles by name.
5. Delete `registry/`, `features/`, `modules/deploy.nix`. Update the CI workflows and
   `lib.autoUpdate.ciMatrix` to iterate over labs instead of naming anklab. Update the
   CLI's schema extraction, `schema.json` and `doctor`.
6. `users/ank`: take `ank.host.name` from `neusis.host.name`; collapse the repeated
   `everywhere` lists.

Check after every commit: compare equal; T0. At the end: T1; `gates.yml` and
`promote.yml` produce the same matrix and the same promotion plan as before (run their
`nix eval` expressions before and after and diff the JSON); grep finds no lab name
under `modules/` outside `labs/`, `users/`, the fleet-only modules and fixtures.

### Phase 4: layout, and the fleet staged apart

Goal: the tree of 4.6, and the fleet separated inside this repo so that leaving is a
copy.

1. Move the library into capability directories, tests beside sources, one capability
   per commit. Content does not change in a move commit.
2. Move the fleet into a second import root, `fleet/`, with the layout of 4.7:
   labs, `users/ank`, fleet-only modules, infra stacks, `secrets/`. The generated
   `flake.nix` imports both roots (`flake-file.outputs` in `dendritic.nix`).
3. Strip personal defaults from library modules into `fleet/users/ank` (F5), and move
   library-shaped code out of the fleet: the three `neusis-ts-*` programs become a
   package of the tailscale capability; `comin-watch` joins auto-update.
4. Rewrite `flakeModules` as in 4.8. Replace both examples with `examples/minimal`
   and add the check that evaluates it.
5. Add the test for M6 and a check that the library evaluates with `fleet/` absent
   (the example check does this).
6. The CLI on the new schema: scaffolds that generate `flake.neusis.labs`, with secrets
   wiring that works in a plain flake-parts repo; a CI test that runs `neusis init` and
   each `neusis add` into a temporary directory and evaluates the result; the fleet's
   names out of the CLI (the default stack `oci-anklab`, the bootstrap directory
   `modules/secrets/bootstrap`, the example hosts). Release the CLI with the scaffold
   change (4.10).

Check after every commit: compare equal; T0. At the end: T1; the example check and the
scaffold test pass; M6's grep is clean.

### Phase 5: server capabilities, then `old_modules/` goes

Goal: a server like oppy can be configured from the library alone (D10, D11).

Appendix C is the port list: seventeen capabilities, with sources, sizes and the points
that need Ank. For each:

1. Read the lab repo's current version (`carpenter-shen-lab/neusis`) and the
   `old_modules/` version. Port the lab's; note in the commit what `old_modules/` had
   that the lab dropped.
2. Write it by rules M1 to M6: site facts (disk serials, MAC addresses, addresses, group
   ids, driver versions) become options with no default.
3. Tests beside it. A VM test where one can run: ZFS, the lab data layout, lab users
   and roles. GPU cannot.
4. Items marked "decision" in appendix C: ask Ank with the options, do not port blind.

Then `examples/lab-server`: a multi-user GPU server with ZFS on disko, the lab data
layout, roles and locked accounts, metrics exporters, built only from library modules
and evaluated by a check. Its acceptance is a parity table: for a fixed list of option
values (kernel modules and parameters, enabled services, ZFS datasets and their
properties, groups, exported filesystems, firewall), the example with oppy's data
against the lab repo's `nixosConfigurations.oppy`, each difference explained. This needs
an experiment first: does the lab repo's flake evaluate from rogue at its own lock?

Last, with Ank's go-ahead: remove `old_modules/` and `.gitmodules`. The `v1` branch and
tag keep them. Say in the commit that four oppy secrets (`slack_webhook`, `alloy_key`,
`tsauthkey`, the bootstrap host key) leave the tree with it.

Check: T0, T1, the VM tests on spirit or oppy; compare equal (no existing machine uses
any of it); the parity table reviewed by Ank.

### Phase 6: rebelfleet is built

Goal: `rebelfleet` `main` builds the same fleet. No machine follows it yet.

Ank first: rename `master` to `v1`, make the repo private, create an empty `main`.

1. Run the experiments of section 6 that this phase names, before the step each guards.
2. `neusis init` the repo with the CLI released in phase 4. Whenever the scaffold is
   wrong, fix it in neusis, not by hand in rebelfleet.
3. Copy `fleet/` from neusis into the layout of 4.7. Set `repo.url` and drop the
   explicit `branch` overrides, so branches become `deploy/<lab>/<group>`.
4. `yajna init project` there. Move the fleet's runbooks and ADRs (appendix D), with a
   table mapping old ADR numbers to new ones, and link the two notebooks through
   `[repos]`.
5. Secrets: copy `.age` sources, rekeyed files and bootstrap keys. `agenix rekey` must
   then change nothing; if it wants to, stop: rekeying is Ank's.
6. Cloud stacks and their encrypted state. The first `plan -detailed-exitcode` on each
   must exit 0; Ank runs it.
7. CI: the gates, promotion and input-update workflows, on self-hosted runners (D12),
   iterating over labs. The GitHub App is installed on rebelfleet and its three secrets
   set, by Ank.
8. Follower credentials for a private repository, as secrets per host and per home.

Check: T0 and T1 in rebelfleet; `fleet-diff <neusis export> <rebelfleet export>
--expect cutover-expected.txt`, where the expected file lists each derivation allowed to
differ and why (the flake registry now has `neusis` as an input; the follower's URL and
branch names). Every other root part equal. Ank reads the expected list.

### Phase 7: cutover

Goal: every machine and home follows rebelfleet. Ank runs every command here; the
implementer writes the runbook in `rebelfleet/docs/` and checks each result.

1. Create the deploy branches in rebelfleet at a signed commit.
2. rogue: `darwin-rebuild switch --flake <rebelfleet>#rogue`. Check that comin now polls
   rebelfleet, that the next commit there deploys, and that secrets decrypt.
3. curiosity, then ghost001 (from the rebelfleet checkout, the way the cloud tutorial
   deploys it), then the homes on the cslab servers and the sparks.
4. Soak for a week. Rollback at any point is the previous generation, which still
   follows neusis; so neusis's `deploy/*` and `testing-*` branches stay untouched until
   the soak ends.
5. In neusis: remove `fleet/`, the fleet workflows and the fleet docs; Ank deletes the
   old deploy and testing branches.

Check: each host's follower reports the rebelfleet commit; `neusis` T0 and T1 pass with
the fleet gone.

### Phase 8: the library on its own

Goal: a newcomer, human or agent, can use and change neusis from its docs.

1. Docs by appendix D. One layout description. `AGENTS.md` rewritten against the tree,
   every command run once. `docs/testing.md` split into a reference and history. The
   site's navigation lists every ADR and the runbooks that stay.
2. `docs/architecture.md` describes the design of section 4; ADR-0002, 0003, 0004, 0005
   and 0007 are marked superseded in part by the new records.
3. neusis CI: library tests, the example checks, the scaffold test. Nothing about
   machines.
4. Fold what rebelfleet taught back: every place the fleet had to work around the
   library is a library issue, fixed here or written down as an open question.

Check: T0, T1; the scaffold test; a fresh agent given only `AGENTS.md` and
`docs/architecture.md` can say where to add a capability and how to test it (use the
pre-reviewer for this).

## 6. Experiments still to run

Each rests on something nobody has checked. Create the `EXP` page and a run with a
script before probing, as the three above were. They need tokens or machines that are
Ank's to provide.

| Before | Question | What a negative result changes |
|--------|----------|--------------------------------|
| Phase 5 example | Does `carpenter-shen-lab/neusis` evaluate `nixosConfigurations.oppy` from rogue at its own lock, without building? | The parity table is made from reading the lab's files, not from evaluated values. |
| Phase 6 step 8 | Does comin 0.15 follow a private GitHub repository with `auth.access_token_path` on NixOS and on darwin, with signature checks unchanged? What kind of token: a fine-grained read-only one, or a deploy key over ssh? | A deploy key and an ssh remote, or rebelfleet stays public. |
| Phase 6 step 8 | Can the home follower (`neusis-follow`: `git ls-remote` and `git fetch` from cron on a spark, from a user timer on a cslab server) read a private repository with a credential held as a home agenix secret? | A read-only public mirror of the deploy branches, or those homes are switched by hand. |
| Phase 6 step 7 | A self-hosted runner on ghost001 (arm, four cores): does it build `nixos-ghost001` and the x86_64 home checks through the remote builders in acceptable time, and where does darwin build? rogue is a laptop. | rogue is left out of CI like curiosity (it is the canary and builds itself), or a runner runs on rogue while it is awake. |
| Phase 6 step 5 | Does `agenix rekey` in rebelfleet, with the files at their new paths, leave every rekeyed file as it is? | Ank rekeys once, and the comparison's expected list gains the secrets. |
| Phase 2 step 4 | Do sandhi's, saarthi's, nitya's, anvesana's and disko's modules stay inert when imported everywhere? (Experiment 3 covered home-manager, agenix, agenix-rekey and comin only.) | Those that act on import stay explicit imports in the machine that uses them. |

## 7. Risks

- **A private rebelfleet does not make the fleet private.** neusis is public, and its
  history keeps every machine file, host name and encrypted secret up to the cutover. If
  the reason for a private repository is to hide what is already published, that needs a
  history rewrite of neusis, which this plan does not do. Ask Ank which he means.
- **A long refactor under a moving `main`.** Mitigation: phases 1 to 4 are sequences of
  small commits that each compare equal, so any prefix can be merged.
- **Self-hosted runners are new infrastructure.** The fleet has no x86_64 machine of its
  own; the x86 builders are cslab's servers, whose systems the lab manages.
- **Equality is silent about unused code.** Phase 5's modules are used by no machine of
  Ank's. Their tests and the example are all that holds them.
- **Released CLI binaries read templates from `main`.** See 4.10.
- **The docs site is generated on another branch** and breaks when paths it reads move.
- **Lab users are people.** The mechanism is ported; the fourteen cslab users and their
  keys are the lab's and are not copied into either repo.

## 8. Not doing

- Roles as options (`docs/future-considerations.md`): still no second set of roles.
- A lab-level module applied to every machine of a lab: a `_common.nix` imported by
  three machine files does it without schema.
- Reusable GitHub workflows shipped by the library: worth doing when a second fleet
  wants the pipeline; until then rebelfleet owns its workflows.
- Any change to kalam beyond moving its directory.
- Changing an ADR from `proposed` to `accepted`: that is Ank's, and seven implemented
  ones are waiting (0019, 0026, 0028, 0032, 0033, 0034, 0037).
- Rewriting neusis's history.

## Appendix A: where each file goes

| Today | Phase | Destination |
|-------|-------|-------------|
| `modules/dendritic.nix`, `system-pkgs.nix`, `overlays.nix`, `features/flake/{shell,agenix-rekey,terranix,_terranix-defaults}.nix` | 4 | `modules/flake/` (terranix defaults join `cloud/`) |
| `modules/features/flake/fresh-apps.nix` | 4 | fleet: an input beside its only user, `users/ank/_packages.nix` |
| `modules/flakeModules.nix`, `lib/neusis-options.nix`, `lib/neusisOS.nix`, `agnosticModules/{hm-system-init,re-export-all}.nix`, `deploy.nix`, `tests/machines/checks.nix` | 3, 4 | `modules/core/` |
| `agnosticModules/auto-update.nix`, `lib/auto-update.nix`, `features/agnostic/auto-update.nix`, `homeModules/home-update.nix`, `homeModules/_home-follow/`, `packages/neusis-{promote,switch-check,notify}/` | 2 to 4 | `modules/auto-update/`; the feature becomes defaults |
| `agnosticModules/build-{client,server}.nix`, `features/agnostic/distributed-builds.nix`, `features/darwin/linux-builder.nix` | 2 to 4 | `modules/builds/` |
| `agnosticModules/attic.nix` | 4 | `modules/cache/` |
| `agnosticModules/secrets.nix`, `homeModules/secrets.nix`, `lib/agenix-generators.nix` | 2, 4 | `modules/secrets/` |
| `agnosticModules/signing.nix`, `homeModules/signing.nix`, `lib/darwin-signing.nix` | 2, 4 | `modules/signing/` |
| `agnosticModules/tailscale/`, `features/agnostic/{ank,anklab,cslab}_mesh.nix`, the `neusis-ts-*` programs in `users/ank/services/tailnet-admin.nix` | 2 to 4 | `modules/tailscale/`; the meshes become `labs.<lab>.tailnets` |
| `agnosticModules/{kanata,smb-mount,disk-alert,cloudflare-tunnel}` | 4 | a directory each; `features/darwin/setup-keyboard.nix` becomes lines in rogue |
| `features/agnostic/{nix-settings,nix-pkgs}.nix` | 2, 4 | `modules/nix/`; the list of third-party caches moves to the fleet |
| `features/agnostic/remote-access.nix` | 2, 4 | `modules/remote-access/` |
| `features/darwin/{system-defaults,nix-homebrew,theme,default}.nix` | 2, 4 | `modules/darwin-defaults/`, `modules/homebrew/` (taps become data in the fleet); the font and the aggregator become lines in rogue |
| `terranixModules/`, `features/nixos/oci-guest.nix`, `lib/cloud.nix`, `images/oci-base.nix` | 4 | `modules/cloud/` |
| `features/nixos/metrics-hub{,-grafana-cloud}.nix`, `features/agnostic/anvesana-monitor.nix` | 4, 5 | `modules/metrics/`, joined by the exporters of phase 5 |
| `features/nixos/{saarthi-hub,nitya-server,nitya-token-probe,leoank-peer-relay}.nix`, the system parts of `users/ank/services/sandhi.nix` | 4 | fleet: `fleet/` modules with an `enable` |
| `homeModules/<name>` (the rest) | 4 | `modules/<name>/`, personal defaults to `users/ank` |
| `features/hm/mac-app-util.nix` | 2, 4 | `modules/mac-app-util/`, imported by name |
| `packages/kalam/`, `lib/kalam.nix`, `lib/_kalam/` | 4 | `modules/kalam/` |
| `packages/gclb/` | 4 | `modules/supercharged-git/` |
| `packages/neusis-cli/` | 4 | `modules/cli/` |
| `modules/tests/harness.nix`, `_fixtures/`, `vm/` | 4 | `modules/testing/`; VM tests beside their capability |
| `registry/`, `machines/`, `users/`, `infra/`, `secrets/`, root `infra/` | 3, 4, 6 | `fleet/`, then rebelfleet |
| `scripts/reprovision-ghost001.sh` | 6 | rebelfleet |
| `scripts/nix-file-cache-prune.py` | 6 | rebelfleet, with `docs/lmb/` |

## Appendix B: the contract surface

What reads a name from outside `modules/`. Change the reader with the name.

| Reader | Reads |
|--------|-------|
| `cli/internal/cloud/cloud.go` | `neusis.machines.<host>.hostPubkey`; `<stack>.terraform`; output `instances.value.<host>.public_ip`; `nixosConfigurations.<host>`; `modules/secrets/bootstrap` |
| `cli/internal/nix/nix.go` | `.#write-flake` |
| `cli/cmd/builders.go`, `internal/builders/edit.go` | `/etc/nix/builders`, `/etc/nix/builders.default`, `/etc/nix/remote-build-key` |
| `cli/internal/schema/extract.nix` | `modules/lib/neusis-options.nix`, walked as `flake.neusis.machines` and `users.*.neusisOS` |
| `cli/internal/doctor/doctor.go` | regexes over source; `modules/systems.nix` or `modules/deploy.nix` as the entry point |
| `cli/internal/tmpl/files/**`, `schema/files/schema.json` | fetched from `main` by released binaries |
| `cli/cmd/cloud.go:44`, `internal/source/source.go` | `oci-anklab`; `leoank/neusis@main` |
| `.github/workflows/gates.yml` | `neusis.lib.autoUpdate.ciMatrix`, `neusis.registry.deployGroups.anklab`, `checks.<system>.<name>` |
| `.github/workflows/promote.yml` | `neusis.registry.deployGroups.anklab` (`branch`, `after`, `soakHours`, `machines[].hostname`, `.system`), `.#neusis-promote` |
| `.github/workflows/tests.yml` | `.#neusis-test`, `NEUSIS_TEST_SYSTEM`, `pkg-*`, `neusis-promote-cases`, `neusis-switch-check-cases`, `kalam-zero-headless*`, `vm-*` |
| `.github/workflows/kalam-zero-release.yml` | the kalam checks, `packages.x86_64-linux.kalam-zero-init` |
| `.github/scripts/alert.sh`, `move-pins.sh` | `.#neusis-notify`; `modules/*.nix`, `cli/internal/wizard/wizard.go`, `.#write-flake` |
| `gh-pages`: `gen/{meta,options}.nix`, `gen/cli/default.nix`, `nav.md` | `neusis.neusis.lib.*`, `neusis.templates`, `neusis.packages.<system>.*.meta`, `neusis.homeModules`, `neusis.darwinModules`, `neusis.inputs.{home-manager,agenix,agenix-rekey}`, `modules/lib/neusis-options.nix`, every `docs/**/*.md` |
| The builders and the gates | check names `nixos-<host>`, `darwin-<host>`, `home-<user>@<host>`; branches `deploy/<group>`, `testing-<host>` |
| Code comments in about 19 files | section numbers of `docs/auto-update-spec.md` |

## Appendix C: server capabilities to port

Source: the lab repo first (D11); the `old_modules/` paths are where each began. Sizes:
S under 50 lines, M under 200, L more.

| Capability | From `old_modules/` | Size | Decision for Ank |
|------------|--------------------|------|------------------|
| server-base | `machines/common/{system,nosleep,us_eng,networking,ssh}.nix` | S | v1 turns the firewall off and allows root and password ssh; timezone is fixed to New York |
| admin-sudo | `machines/common/sudo.nix` | S | none |
| gpu-nvidia | `machines/common/gpu/{nvidia_dc,nvidia}.nix`, `oppy/system.nix` | M | driver pinned to 565.57.01; `open = false`; the fabric manager override is specific to one card |
| containers-virt | `machines/common/virtualization.nix` | S to M | `amd_iommu=off`; files owned by `ank`; looking-glass leftovers |
| zfs-storage | `modules/nixos/zfs.nix`, both `boot.nix` | S | forced import; `zpool import -fa` at activation; karkinos' `chmod 0777 -R` |
| disko-layouts | `oppy/deployment/disko.nix`, `karkinos/disko.nix` | M | both are stripes with disk serials written in; port as one layout taking disks, raid mode and datasets |
| lab-data-layout | `modules/nixos/cslab-infrastructure.nix` and its test script | M | group name and id; take users from the lab, not a file path |
| lab-users | `users/cslab*.nix`, `homes/common/{home_manager,gpu_tools}.nix` | M | mechanism and a generic lab-user home bundle only; the people stay in the lab's repo |
| lab-policy | `modules/nixos/cslab-monitoring.nix`, `cslab-scripts/` | M | Slack webhook, or `neusis-notify` |
| server-metrics | the exporter parts of `modules/nixos/monitoring.nix` | M to L | do not port whole: Grafana's admin password is written to the store; add exporters (node, GPU, ZFS, IPMI) and scrape them from the metrics hub |
| ipmi | `oppy/services.nix`, `oppy/packages.nix` | S | none |
| server-networking | `oppy/network.nix`, `modules/nixos/bonding.nix` | M | every address and MAC becomes an option |
| nfs-exports | `oppy/services.nix` | S | peers, idmap domain, squash ids are site facts |
| ollama | `oppy/ollama.nix`, `karkinos/misc.nix` | S | listens on all addresses with no firewall |
| installer-images | `pkgs/kexec_tailscale.nix`, `oppy/system.nix`, `*/vm.nix` | M | nixos-generators or nixpkgs' own image builders; generalise curiosity's live image |
| desktop-on-server | `karkinos/misc.nix`, `modules/nixos/sunshine.nix`, `common/pipewire.nix` | S | optional; upstream `services.sunshine` instead of the wrapper |
| server VM test | the idea of `flakeModules/checks/machines/oppy.nix` | S to M | none |

Not ported, with the reason: netbird (never wired, needs a library that is gone),
nvidia-vgpu (unused, wrong package file), xilinx and intel-fpgas (cannot evaluate), the
router, guacamole, vncserver and open-webui experiments, empty stubs, `chiral` (WSL; only
if a WSL host is wanted), and everything v2 already has.

Also found: v1's tailscale set `TimeoutStartSec=30s` on the autoconnect unit and v2 does
not. Check whether the lab repo still carries it before deciding.

## Appendix D: documents

| Document | Disposition |
|----------|-------------|
| `README.md` | keep; layout section points to the architecture |
| `AGENTS.md` | rewrite Layout and Commands against the tree (phase 8); three directories it names do not exist, the dev shell contents are wrong, `/etc/nix/machines` is stale, day-2 for ghost001 is comin, not `neusis cloud deploy` |
| `docs/overview.md`, `modules/README.md` | merge into `docs/architecture.md`, remove |
| `docs/architecture.md` | rewrite to section 4 |
| `docs/testing.md` | split: reference (quick start, the ladder, conventions) and history |
| `docs/cache.md`, `darwin-signing.md`, `darwin-locked-store-apps.md`, `future-considerations.md`, `kalam/*`, the five module tutorials | keep (add `tools.antigravity` to the agent-harness tutorial) |
| `docs/auto-update-spec.md` | keep as the design, since code cites its sections; fix the cache section (`features.agnostic.neusis-cache` never existed), the comin version, the group example |
| `docs/auto-update-guide.md`, `github-bot-setup.md` | rebelfleet; fix canary membership, comin version, standalone homes, the "nothing reads these yet" line |
| `docs/cloud/tutorial.md` | split: the library's part stays (modules, base image, bootstrap), the fleet's runbook moves; fix module count, builders, the grafana stack |
| `docs/curiosity-install.md`, `docs/lmb/*`, `docs/mail/aerc.md` | rebelfleet; `compute.md` lists sparks 1, 2, 4, 5 where the registry has 1, 3, 4, 5 |
| `docs/porting.md`, `cloud-terranix-{spec,plan,progress}.md`, `attic-cache-setup.md`, `tailmux-proxy-{spec,agent-prompt}.md`, `ank/shortcuts.md` | `docs/history/` with a status line |
| `docs/index.md` | remove (empty) |
| `docs/cleanup.md` | Ank's prompt for this plan, untracked; every `docs/**/*.md` is published by the site, so keep it out of git or move it under `notes/` |
| `docs/decisions/` | library ADRs stay; fleet ADRs (0008, 0011 to 0014, 0019 to 0037 where they concern machines) are copied to rebelfleet with a number map and stay here as history; README row for 0014 corrected; site navigation lists them all |
| `old_modules/README.md` | goes with the tree |

## Appendix E: ADRs to write in phase 0

| ADR | Decision | Status | Supersedes |
|-----|----------|--------|-----------|
| next | neusis is a library; the fleet lives in rebelfleet (D1, D2, D3) | accepted | the "library as well as a fleet" goal in the architecture |
| next | A lab owns its machines, roles, deploy groups, signers, builders, tailnets and secrets, under `flake.neusis.labs` (D4, D5) | accepted | the registry part of ADR-0003 |
| next | The library is laid out by capability, with tests beside the code (D6) | accepted | "names carry no meaning" in ADR-0002; the mirrored tree in ADR-0007 |
| next | The builders import every neusis module; a module is inert until enabled, and a test holds that (D7, experiment 3) | accepted | features in ADR-0005 |
| next | A module picks its platform parts from `_class` and imports its own upstream module (experiment 1) | proposed | ADR-0004 |
| next | A lab's wiring is option defaults read from `neusis.lab` and `neusis.host`; features go | proposed | features in ADR-0005 |
| next | A refactor step is proven by derivation equality (experiment 2) | proposed | extends ADR-0007 |
| next | One option namespace per capability, `neusis.<capability>` (P1 in 4.3) | proposed | |
| next | Library code closes over its own flake; flakeModules take the neusis flake as an argument; a consumer owns three pins (P2 in 4.5, P3 in 4.8) | proposed | |
| next | v1's server capabilities are ported from the lab's repo, then `old_modules/` is removed (D9 to D11) | accepted | ADR-0009 in part |
| rebelfleet 0001 | A project notebook of its own (D8) | accepted | |
| rebelfleet 0002 | Private repository; followers hold a read credential; gates on self-hosted runners (D3, D12) | accepted, details after the experiments | ADR-0012 and 0013 in part |
