# Cleanup plan: the library and the fleet come apart

Status: approved by Ank, 2026-12-23, and being implemented on `neusis/cleanup`; the phases'
pages (PHS, *Cleanup 1* to *10*) say how far it is and where it was departed from. Written by agent:claude over several
sessions on 2026-12-22 and 23 ([[AGS-20261222-qh4k6s]] the first) from the request in
`docs/cleanup.md`. It is addressed to the agent who will
implement it. It has been pre-reviewed three times ([[REV-20261222-rg6ej3]], threads T1
to T17), and each thread is answered in the text.

## 1. What this is

A critical review of neusis as it stands, the design it should move to, and the order of
work to get there without changing any machine on the way. The outcome is two
repositories:

- **neusis** (public, this repo) becomes a library: modules, a typed schema for labs,
  builders, an access model, the CLI, tests. It names no lab, host or person.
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
- Every step in phases 1 to 5 must leave all machines, homes and packages unchanged.
  That is checked, not argued: see *The derivation comparison* in section 4.11. If a
  step cannot be made equal, stop and say why before committing it. Phase 6 renames
  programs, so its differences are listed in advance and nothing else may differ.
- A phase that makes a line of `AGENTS.md`, or of the *Design* bullets on the project
  page, false corrects that line in the same phase. Every agent in this repo is told to
  follow `AGENTS.md` exactly, the implementer at the start of each phase and Ank's other
  sessions on `main` among them, so it cannot wait for the rewrite in phase 10: after
  phase 2 it would still say to dispatch on `options ? systemd` and to put modules in
  `agnosticModules/` and `features/`; after phase 5, to put tests under
  `modules/tests/`; after phase 6, to run `neusis cloud deploy` and
  `nix run .#neusis-test`. Phase 10 rewrites the whole; each phase keeps it true.
- The number of nix-unit cases (474 today, in 114 files) may only fall with a stated
  reason per removed case. Record the count at the start and end of each phase.
- Ank keeps committing to `main` while this runs. Work in small phases on a
  `yajna worktree PRJ-0001 <topic>` branch, rebase often, and do the file moves of phase 5
  in short windows he has agreed to.

## 2. Decisions already made

Ank made these on 2026-12-22 in the two sessions above. Record them as ADRs in phase 0,
with status `accepted`.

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
| D13 | The role layer becomes a proper access model, for accounts first. It must be able to grow to other resources later, as a separate phase after the migration, resting on Cedar or something like it. | "start with 1 but also make it possible to do 2 later as a separate phase after this migration. We may want to use cedar library or something like it" |
| D14 | The lib functions become simpler and composable. | "They can be made simpler and more composable" |
| D15 | The CLI is a small core with extensions, found on `PATH` like git's. A capability brings its own extension; the shell programs in `packages/` become extensions. | "On PATH, like git"; "unified inside neusis cli and can be opted in by each machine as neusis cli extensions.. like how it is for gh cli" |
| D16 | The CLI's commands are grouped by audience: `neusis repo` for authors, `neusis machine` for operators, extensions named after capabilities for a host's admin. The download for people without Nix carries the repo group only. | "By audience" |
| D17 | `neusis doctor` evaluates the schema instead of parsing sources; its checks move into Nix. | "Evaluate, don't parse" |
| D18 | What neusis's public history already holds (machine files, host names, encrypted secrets) stays published; no history rewrite. Ank rotates his secrets later. | "I am okay with already public history. I'll rotate my secrets later." |
| D19 | The home-only labs, cslab and lmb, each get their own ungated `canary` deploy group. | "home only labs get their own ungated canary group" |
| D21 | A test file declares its cases only; the harness supplies the context and names the group after the file's path. | "Cases only" |
| D22 | `neusis test --changed` selects eval tests by location: a changed capability's own groups, plus the groups of directories that mention it; everything for core, the harness or the lock. CI always runs everything. | "Directory plus mentions" |
| D23 | The runner is the `neusis test` extension, for eval tests and for checks; with `--changed`, checks are selected exactly, by which derivations differ from the base. | "One command, 'neusis test'" |
| D24 | One naming scheme for the harness's helpers and for check names. | "One scheme for both" |
| D25 | At the end of the migration the three instruction files agents read are brought up to date: `AGENTS.md` in neusis, `AGENTS.md` in rebelfleet, and the guidelines file the agent-harness capability installs on every machine. | "we then also need to update the agents.md file in this repo, in the fleet repo and also in the agent harness capability" |
| D20 | A capability can be developed in a fleet first and then moved into neusis: the test harness is given to consumers, a fleet's capabilities follow the library's shape and rules, and the procedure is written down. | "can a capability be first developed in a fleet repo and then upstreamed into neusis?"; "add these three things" |

Decisions this document makes, for Ank to accept or change at review, are marked
*(proposed)* where they appear in section 4 and listed in appendix E. Record them as
`proposed`.

## 3. The review

### 3.1 Evidence

Eleven experiments were run for this plan, each with a script and a recorded run:

| Experiment | Finding |
|------------|---------|
| [[EXP-20261222-qkqyyn]] | `_class` is a module argument on NixOS, nix-darwin and home-manager 26.11 (`nixos`, `darwin`, `homeManager`), and `imports` may depend on it. A module can import its own platform dependency. |
| [[EXP-20261222-qmvy51]] | The flake's source path reaches no machine or home. A docs-only change and a moved module file leave the `drvPath` of all 13 roots identical (68,155 derivations); a real change is caught and located. About one minute per comparison. |
| [[EXP-20261222-r735pr]] | On NixOS, all 12 neusis system modules plus home-manager, agenix and comin change nothing when imported and not enabled. Exceptions: `tailscale` changes a darwin system on import (a bug), agenix-rekey asserts a master identity on import, home `secrets` is on by default, and an umbrella cannot be imported beside its separately exported tools. |
| [[EXP-20261222-s1w9ks]] | The other upstream modules the fleet imports (sandhi, saarthi, nitya, anvesana's monitor, disko, bootvine, nix-homebrew, yajna, stylix, agenix for homes) are inert alone, 24 of 25. mac-app-util's home module changes the home on import. |
| [[EXP-20261222-s1waj4]] | Today's admin role names 8 groups; ghost001 has 2 of them and curiosity 3. On rogue a role sets nothing. A user given admin and guest gets admin with no message; admin and locked keeps `wheel` and fails only because the shells differ. |
| [[EXP-20261222-s1wat4]] | A flakeModule that takes the library's flake as an argument builds a consumer's machine from the consumer's nixpkgs (27.05 against the library's 26.11), with the library's module and its upstream module (comin, chosen by `_class`), though the consumer has no comin input. |
| [[EXP-20261222-s1wb5g]] | An access model in Cedar's terms, resolved in a few lines of Nix, agrees with `cedar authorize` (cedar 4.14.1, in the locked nixpkgs) on all 60 decisions of a sample that includes a forbid; the exported policies pass `cedar validate`. |
| [[EXP-20261222-s1wbqp]] | The lab's repo is public and evaluates oppy to a toplevel derivation from rogue in about four minutes, no build. Its values already differ from `old_modules/` on the firewall (on), the nvidia driver (580.159.03) and the IOMMU (`amd_iommu=on`). |
| [[EXP-20261222-sxjjm0]] | A consumer that imports the harness as a flakeModule runs its own nix-unit case on its own nixpkgs; the inert case passes for an enable-gated module and fails for one that acts on import. |
| [[EXP-20261222-szeftz]] | The module system gives each of the 111 test groups its defining file. A run costs 1.8 s before its first case and 95.5 s for all 474; the time is spread, with a few heavy groups (the OCI image: 13 s for three cases). |
| [[EXP-20261223-03nxx8]] | A capability moved from a fleet's flake into the library's leaves the fleet's machine the same derivation when the library's nixpkgs follows the fleet's, and a different one when the library keeps its own pin. |

Four read-only audits (docs against code, the home-manager layer, the consumer surface
and tooling, `old_modules/`) and a pre-review of the first draft supplied the rest.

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
- Fleet code defines library-shaped things: `users/ank/host.nix` declares options, and
  most of `users/ank/services/tailnet-admin.nix` (397 lines) is three shell programs.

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
- `lib.utils.helloWorld` is the whole of `lib/utils.nix`; one example calls it.
- `mkAdmin`, `mkRegular`, `mkGuest`, `mkLocked` and `mkDynamicUsers` are aliases that
  only tests call.
- The home `stateVersion` default `"25.11"` is written in two files with a comment
  asking to keep them in sync.
- System and home `secrets.nix`, and system and home `signing.nix`, repeat each other's
  option declarations.
- `homeModules/claude-remote.nix` and `_msgvault-sync.nix` are used by nothing.
- 28 tool modules are exported apart from their umbrellas; only the umbrellas import
  them, through those exports.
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

F13. **The lib is one pipeline that cannot be taken apart.** `mkNeusisFlake` turns
registries into three sets of configurations through private helpers (`mkUser`,
`mkHmInitModules`, `mkSpecialArgs`, `pkgsFor`). Whatever needs a variant rebuilds the
pipeline: `lib.cloud.mkOciBaseImage` calls `nixosSystem` itself with its own
specialArgs, the VM tests and `curiosity-live` assemble their own module lists.
`mkNeusisOS` and `mkNeusisDarwinOS` are near copies that each take nine named
arguments copied out of the machine entry, some "for signature parity" and ignored. The
lib's namespaces are `rec` attrsets, one file each by necessity, with public aliases
beside private functions that would be the useful ones.

F14. **The role layer is weak** ([[EXP-20261222-s1waj4]]).
- A role is a fixed list of Linux groups in the lib. It names permissions a machine
  cannot grant: six of admin's eight groups do not exist on ghost001.
- A role applies to a whole registry. To give a machine a different set of people, v1
  made a second registry (`cslab_karkinos`); there is no "this user, this role, these
  machines".
- "Locked" is a role, though it is the state of an account. A user who is admin in one
  registry and locked in another keeps `wheel`; the contradiction surfaces only because
  the two roles set different shells.
- darwin ignores roles. Nix trust, sudo rules and ssh access are decided elsewhere, by
  hand.
- Nothing shows who can do what where, and nothing checks it. v1 had a weekly audit of
  `wheel` membership; v2 has none.

F15. **The CLI is three tools in one binary, and ten more beside it.**
- For repo authors: `init`, `add`, `doctor`, `update`. For operators provisioning
  machines: `anywhere`, `cloud`. For a host's admin: `builders`. They share a root
  command and nothing else.
- Around it are shell programs that are commands of the same tool: `neusis-notify`,
  `neusis-promote`, `neusis-switch-check`, `neusis-follow`, `neusis-ts-authkey`,
  `neusis-ts-routes`, `neusis-ts-devices` (inline in a user's directory),
  `neusis-ts-<profile>`, `comin-watch`, `smb-<mount>`. Each is installed by whichever
  module or bundle happened to need it.
- `doctor` is 937 lines of regular expressions over the Nix sources, rediscovering
  machines, users and registries that the typed schema already knows.
- The CLI names the fleet: a default stack `oci-anklab`, the directory
  `modules/secrets/bootstrap`, `leoank/neusis@main` as the source of templates.
- The scaffolds are never evaluated by a test.

F16. **The test harness works, and has grown without a design.**
- A test file is mostly wrapper: `perSystem`, the helpers fetched on the first line (85
  of 114 files), and a group name written by hand that restates the directory
  (`hm-brave`, `feature-remote-access`: 107 of 111 groups).
- The three evaluators have three shapes: `evalHm { pkgs, modules }`,
  `evalDarwin { modules, system }`, `evalNixos { modules, system }`. Tests get a second
  package set, `testPkgs`, beside `pkgs`.
- The fixtures are schema values typed out by hand, every field of three machines, so
  a new field means editing them.
- A helper that serves one capability (`seededBuilders`, four files) sits in the shared
  harness.
- Checks are named five ways: `nixos-<host>`, `pkg-<name>`, `tofu-validate-<stack>`,
  `<tool>-cases`, `kalam-zero-headless-…`.
- The runner is a hundred lines of shell inside a Nix string. It can run everything or
  nothing: no way to name a group, and no way to run what a change touches, though a
  full run is a minute and a half.
- The harness evaluates with neusis's own flake and is in no flakeModule, so a consumer
  has no tests in this form (F6).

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
  time. It should be, and the lab should own machines, access, deploy groups, signers,
  builders, tailnets and secrets.
- **Unifying things.** Four: the lab is data and modules default from it (4.4); one
  module per capability, inert until enabled, present everywhere, bringing its own CLI
  extension (4.3, 4.10); access as one model resolved per machine (4.5); and one proof
  for every refactor step, derivation equality (4.11).

## 4. Target design

### 4.1 Two repositories

| Lives in neusis (library) | Lives in rebelfleet (fleet) |
|---------------------------|-----------------------------|
| The schema (`flake.neusis.labs`, `users`), the lib and builders | The labs anklab, cslab, lmb: their data and machines |
| Every capability module, for systems and homes, with its CLI extension | `users/ank`: bundles, per-host homes, keys, personal defaults |
| The access model and its permission catalogue | Each lab's roles, bindings and forbids |
| neusis-built packages, kalam | Fleet-only modules: saarthi-hub, nitya, sandhi wiring, leoank peer relay |
| terranix modules, OCI base image builder | The terranix stacks and their encrypted state |
| The CLI core and its scaffolds | Secrets (`.age` sources, rekeyed files, bootstrap keys) |
| Test harness, fixtures, VM tests, the comparison tool | `deploy/<lab>/<group>` and `testing-<host>` branches, gates and promotion workflows |
| Library docs, library ADRs, tutorials | Fleet runbooks and ADRs, the fleet's notebook |
| Two example consumers, evaluated in CI | Fleet-only CLI extensions (`lmb-quota`) |
| | Capabilities being grown here before they move to the library (4.15) |

The rule that decides a doubtful case: **the library names no lab, host, person or
repository URL.** A module that only wires another flake's module to a lab's secrets is
fleet. A module with a personal default keeps the option and loses the default.

### 4.2 Schema

```nix
flake.neusis = {
  # A person. Belongs to no lab; labs give access by name.
  users.<name> = {
    username;                 # default: the attribute name
    fullName; shell; sshKeys;
    bundles.<bundle> = <home module>;      # was hmBundles
    homes.<host> = [ <home module> … ];    # was neusisOS.machineToBundlesMap
  };

  labs.<lab> = {
    repo.url;                              # what this lab's followers pull
    access = {                             # 4.5; replaces the four role lists
      roles.<role> = [ "<permission>" … ];
      bindings = [ { users; role; machines; } … ];
      forbids = [ { users; permission; machines; } … ];
    };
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
user, the four role lists, and `registry.users.all`.

A lab field exists only when a module reads it. Add none on speculation; the list above
is what today's features need.

Home configurations: `homeConfigurations."<user>@<host>"` exists for every user with a
`homes.<host>` entry, on any machine of any lab. On a `manage = "system"` machine the
same modules are also wired into the system for the users who have an account there, as
now.

### 4.3 Modules

Six rules. Each has a check.

| Rule | Check |
|------|-------|
| M1. One capability has one directory, one option namespace `neusis.<capability>`, and one export name, all the same word. System and home parts share the namespace. *(Proposed. It drops the `neusis.services.` level, because every attempt at a rule for it needed judgement.)* | A test compares each export's declared options with its name. |
| M2. A module declares `enable`, default false, and changes nothing until it is set. | The inert test (4.11). |
| M3. A system module chooses its platform parts from `_class`, and imports the upstream module it sits on itself (`inputs.comin."${_class}Modules".comin`). No `options ? systemd`. *(Proposed; supersedes ADR-0004.)* | No machine file imports an upstream module that a neusis module needs. |
| M4. A module takes its data as options. An option's default may read `config.neusis.lab` and `config.neusis.host` (4.4). It never reads a lab by name. | grep: no `neusis.labs.<literal>` under `modules/`. |
| M5. A library module reaches neusis's own packages, lib and sibling modules through the flake-parts closure it is defined in, never through `inputs` or `outputs` specialArgs. | The consumer examples evaluate (4.9). |
| M6. No lab, host, person or repository URL. | A grep test with the fleet's names, kept in the fleet-free tree. |

Consequences:

- `flake.neusis.features` goes. A generic preset becomes an ordinary module with an
  `enable` (`neusis.nix`, `neusis.remote-access`, `neusis.darwin-defaults`,
  `neusis.homebrew`, `neusis.linux-builder`, `neusis.cloud.oci-guest`). A lab-wiring
  feature becomes option defaults read from the lab (4.4). What is left is fleet code:
  modules with an `enable`, listed in `flake.neusis.modules` (4.6).
- `agnosticModules` and `re-export-all.nix` stay as a mechanism, renamed
  `systemModules`: a module written once is exported under `nixosModules` and
  `darwinModules`. A module for one platform declares `_class` so importing it into the
  other fails with a clear message.
- The 28 tools are no longer exported apart. An umbrella imports its tools from files
  beside it and keeps its `tools.<tool>.enable` options.
- `nixosModules.default`, `darwinModules.default` and `homeModules.default` hold every
  neusis module of that class that passes the inert test. The builders import them (D7),
  with the upstream modules they sit on: experiments 3 and 4 found all of those inert
  except the two below.
- **Secrets are the exception, in two steps.** agenix-rekey asserts a master identity as
  soon as it is imported; the system `secrets` module fails without agenix-rekey's
  options even when not enabled; the home `secrets` module imports agenix-rekey itself.
  So the "secrets set" (agenix, agenix-rekey and the neusis `secrets` module of that
  class) is not in `default`. Until labs exist (phase 2) a machine or bundle imports the
  set by name, one import instead of three. From phase 3 the builders add it to every
  machine and home of a lab that declares `secrets`, and set the master identity from
  the lab, which is what makes agenix-rekey's assertion hold. The home `secrets` module
  gets an ordinary `enable`.
- **mac-app-util** changes a home on import (experiment 4). It is wrapped in a neusis
  module that is not in `default` and is imported by name.

### 4.4 The lab as context

The builders add one small module to every system and every home they build. It sets two
read-only options: `neusis.host` (the machine's entry: name, lab, system, public key,
deploy group, primary user) and `neusis.lab` (the lab's entry, with `builders` resolved
across `builds.from` and access resolved for this machine). Both default to null, so a
module still evaluates alone in a test.

Capability modules use them for defaults, in the module's own file:

| Module | Defaults from the lab |
|--------|----------------------|
| `auto-update`, `home-update` | `url` from `repo.url`; `signers`; `branch` and `pollPeriod` from the host's deploy group; `notify` |
| `build-client`, `build-server` | the builder list; the key and its public half from `builds` |
| `secrets` (system and home) | `hostPubkey` from the host; `masterIdentities` and the storage directory from `secrets` |
| `tailscale` | a profile per `tailnets` entry, with its secrets declared; the default profile |
| accounts | who has an account and what it may do, from `access` (4.5); the initial password from `secrets` |

This is what replaces `anklab_mesh`, `ank_mesh`, `cslab_mesh`, `distributed-builds` and
the `auto-update` feature. A machine in a lab writes `neusis.tailscale.enable = true`.
It is also what makes them usable by a lab other than Ank's.

Home-manager is told the host for the first time, so `users/ank/host.nix`'s
`ank.host.name`, set by hand in five host bundles, comes from `neusis.host.name`.

### 4.5 Access

The model is Cedar's, written as Nix data (D13). A **principal** is a user. An
**action** is a permission (`login`, `sudo`, `containers`). A **resource** is a machine,
which sits in a lab. A **binding** is a permit: these users, the actions of this role,
on these machines or on the whole lab. A **forbid** wins over every permit. Nothing is
permitted by default.

Apart from `ank`, the users in this example are made up.

```nix
labs.cslab.access = {
  roles = {
    admin  = [ "login" "sudo" "containers" "virt" "data" "nix-trusted" ];
    member = [ "login" "containers" "data" ];
    guest  = [ "login" ];
  };
  bindings = [
    { users = [ "ank" ];            role = "admin";  machines = "*"; }
    { users = [ "alice" "bob" ];    role = "member"; machines = [ "oppy" ]; }
  ];
  forbids = [                       # an account kept, with its data, but closed
    { users = [ "carol" ]; permission = "login"; machines = "*"; }
  ];
};
```

A permission means something only where a module says what it does. The library's
catalogue (`neusis.access.permissions.<name>`) maps each to groups, sudo rules and nix
trust, and a capability adds its own when enabled:

| Permission | Effect | Declared by |
|------------|--------|-------------|
| `login` | the account can authenticate; without it, a nologin shell and a locked password | accounts |
| `sudo` | `wheel` | accounts |
| `input`, `network` | `input`; `networkmanager` | accounts |
| `nix-trusted` | `nix.settings.trusted-users` | `nix` |
| `containers`, `virt` | `podman`, `docker`; `libvirtd`, `qemu-libvirtd` | the virtualization capability (phase 7) |
| `data` | the lab's shared data group | the lab data layout (phase 7) |
| `ipmi` | `ipmiusers` | the ipmi capability (phase 7) |

On a machine, a user who is permitted anything there has an account. The account gets
the effects of the permissions it holds that some enabled module declares, and of those,
the groups the machine really has. So a role never names a group that does not exist,
a role can differ by machine without a second registry, and a locked account is a rule
that says so. On darwin an account is its description, home and keys, as now; only
`nix-trusted` has an effect there. Home bundles stay with the user (`homes.<host>`).

Resolution is pure Nix, in the lib (`lib.access.decide user permission machine`,
`lib.access.matrix`). Four things keep it honest:

- **Schema errors.** An unknown user, role, permission or machine in a binding fails
  evaluation with the name.
- **Invariants**, as assertions: every `manage = "system"` machine has someone permitted
  `sudo`; a user with `login` has a key or the lab an initial password; a forbid that
  takes `login` from a user who holds `sudo` there is reported, since it is usually a
  mistake.
- **Cedar agrees.** A check exports the fixtures' model as Cedar policies, entities and a
  schema, runs `cedar validate`, and runs `cedar authorize` over the whole matrix
  against the Nix resolver. [[EXP-20261222-s1wb5g]] is that check as an experiment; its
  `model.nix` is the starting point. This is what guarantees the model stays inside what
  Cedar can express, so the later phase can move to Cedar without changing its meaning.
- **A listing.** `neusis access` (4.10) prints who can do what where, and why.

What this phase does not cover, by D13, and what the model leaves room for: resources
other than machines (a secret, a builder, a cache, a tailnet), attributes and
conditions. Those are the later phase (section 5, *Later*).

### 4.6 The lib, in three layers

Each layer is usable without the next (D14). Functions take the schema's own values (a
machine entry, a user), not lists of named arguments copied out of them.

| Layer | What it returns | Functions |
|-------|-----------------|-----------|
| Queries | data, from `flake.neusis` | `lib.labs.{machines, machine, builders, groupOf, ciMatrix}`, `lib.access.{decide, matrix}` |
| Module lists | `[ module … ]`, for whoever evaluates | `lib.modules.{context, accounts, homes, secrets, system}` for a machine; `lib.modules.home` for a user on a machine |
| Evaluators | a configuration | `lib.build.{nixos, darwin, home}`; `lib.build.fleet` for all three output sets |

What it buys:

- The flake outputs are `lib.build.fleet` over the labs. Declaring `flake.neusis.labs`
  is enough: the core module produces `nixosConfigurations`, `darwinConfigurations`,
  `homeConfigurations` and the checks `nixos-<host>`, `darwin-<host>`,
  `home-<user>@<host>` (minus machines with `ci = false`). `modules/deploy.nix` and
  `tests/machines/checks.nix` fold into it.
- A variant reuses a layer instead of the pipeline: the OCI base image is
  `lib.modules.system` plus an image module; a VM test node and `curiosity-live` take
  the same list; an installer image (phase 7) likewise.
- One `nixos` and one `darwin` evaluator over the same module lists. `mkNeusisOS`,
  `mkNeusisDarwinOS`, the parity arguments and the aliases go.
- A lib namespace can be written from more than one file, so a capability's helpers live
  with the capability (`lib.autoUpdate` in `auto-update/`).

Three things the builders set that a module could not know:

- `flake.neusis.modules.{nixos,darwin,home}`: lists a consumer adds to what the builders
  import everywhere. rebelfleet puts its fleet-only modules there.
- `system.configurationRevision`, from the flake that is building (the consumer's
  `self.rev`). Today the `auto-update` feature sets it from its own closure, which after
  the split would be neusis's revision. The comparison cannot see this value (it is null
  in a `path:` tree), so it has a test of its own with a stub flake.
- No `inputs` or `outputs` specialArgs *(proposed)*. Everything under `modules/` in
  either repo is a flake-parts file and closes over its own `self` and `inputs`. The one
  reader of the specialArg that is data, not plumbing (`nix-settings` builds the
  registry from every input), takes the inputs as an option the builders fill with the
  consumer's.

### 4.7 Layout of the library

```
modules/
  flake/          this repo's own plumbing: dendritic, nixpkgs, overlays, dev shell
  core/           schema, lib, builders, context, accounts, access, flakeModules
  <capability>/   everything about one capability
  testing/        harness, fixtures, the inert test, the comparison tool's package
cli/  docs/  examples/  notes/  scripts/
```

A capability directory holds whatever it has of: the system module, the home module,
lib helpers, packages, its CLI extension, data files (in `_` directories),
`<name>.test.nix` beside each source file, `<name>.vm.nix` for a VM test.
`modules/tests/` goes; `_fixtures` and the harness move to `testing/`. `_` keeps one
meaning, "not a module: data or a helper". Nothing is parked in the tree; git history
parks.

The capabilities, from today's files (appendix A has the file-by-file map):

`auto-update` (with home-update, the follower, promote, switch-check, notify),
`builds` (client, server, linux-builder), `cache` (attic), `secrets`, `signing`,
`tailscale`, `kanata`, `smb-mount`, `disk-alert`, `cloudflare-tunnel`, `remote-access`,
`nix`, `homebrew`, `darwin-defaults`, `cloud` (terranix modules, oci-guest, images),
`metrics`, `proot-home`, `supercharged-shell`, `supercharged-git` (with gclb),
`terminal-velocity`, `agent-harness`, `brave`, `brew-cask`, `deskflow`, `hammerspoon`,
`mpd`, `rmpc`, `mac-app-util`, `mail-sync`, `qmd-reindex`, `kalam`, and the server
capabilities of phase 7.

### 4.8 Layout of rebelfleet

Start it with `neusis repo init`, so the scaffold is what a new lab would get.

```
modules/
  flake/                    dendritic, inputs, dev shell
  labs/anklab/              lab.nix, machines/{rogue,ghost001,curiosity}.nix, _curiosity/
  labs/cslab/  labs/lmb/    lab.nix (home-only machines, their builder entries)
  users/ank/                as now
  fleet/<capability>/       saarthi-hub, nitya, sandhi, leoank-peer-relay: a directory each (4.15)
  infra/                    the four terranix stacks
secrets/  infra/<stack>/terraform.tfstate  docs/  notes/  .github/workflows/
```

Lab membership: rogue, ghost001 and curiosity in anklab; oppy, spirit and karkinos in
cslab, `manage = "homes"`, with their builder entries; lgspark1, 3, 4 and 5 in lmb,
likewise. anklab's `builds.from` names all three, and the sparks keep
`clients = [ "rogue" ]`.

Deploy groups of the two home-only labs. Today those seven homes belong to no deploy
group: each follows the branch its `home-update` names (`deploy/canary`), and no gate
builds them. Under D5 and D19 each of the two labs gets one group, `canary`, with
`after = null` and `ci = false`: its branch `deploy/<lab>/canary` moves with every
`main` that passes the shared tests, and the homes build what they follow, as now.

These two groups are created in rebelfleet (phase 8 step 4), not before. While the fleet is in
neusis, every machine follows `deploy/canary` or `deploy/stable`, and an ungated group
sharing `deploy/canary` could move the branch rogue and curiosity follow to a commit
whose rogue build failed. So until the cutover cslab and lmb have no group, and their
homes keep their own branch setting.

What the groups need, none of which exists today:

- A gate per group. `neusis-promote` has one `--gated` flag for every group without
  `after`; a group with `ci = false` must move on the shared tests alone while anklab's
  `canary` waits for its machines' builds.
- Keys qualified by lab. Three groups will be called `canary`, and the groups file, the
  soak records in `refs/notes/neusis-deploy`, `DEPLOY_HOLD`, the report and the alert
  titles are keyed by the bare group name. The signers default renders anklab's; it must
  be the group's lab's.
- `ciMatrix` accepting a home-only machine (its checks are the `home-<user>@<host>`
  ones), for the day `ci` is turned on for them; today it throws for one.

Two consequences Ank has accepted with D19: these homes no longer wait for rogue's
system gate, which today holds `deploy/canary` back, and `after` does not reach across
labs.

### 4.9 The consumer surface

A flakeModule that a consumer imports is evaluated in the consumer's flake. Today that
is an accident of which files are on a list. Make it a rule *(proposed)*,
which [[EXP-20261222-s1wat4]] shows working:

- `flakeModules.default` is the schema, the lib and the builders. Its files take the
  neusis flake as an argument (`import ./_build.nix { neusis = self; }`), so there are
  two clearly named sources: `neusis` for the library's own modules, packages and the
  upstream inputs its modules were written against (comin, agenix, agenix-rekey); and
  the consumer's `inputs` for the three pins a consumer must own: nixpkgs, home-manager
  and nix-darwin.
- Everything else is reached as `inputs.neusis.<output>` and is evaluated in neusis.
- `flakeModules.agenix` and `.terranix` are rewritten the same way, with their
  `flake-file.inputs` in a separate file, so a plain flake-parts consumer can use them.
  `flakeModules.options`, `.lib` and `.darwin-system-defaults` go: the first two are
  parts of `default` nobody imports alone, the third is `darwinModules.darwin-defaults`.
- `flakeModules.testing` gives a consumer the test harness (4.14): the option its
  tests are written into, the evaluators on the library's fixtures and the consumer's
  pins, the runner, and the inert test applied to whatever the consumer lists in
  `flake.neusis.modules`. [[EXP-20261222-sxjjm0]] shows it working: a consumer's own
  case passes on the consumer's nixpkgs, and the inert case fails for a module that acts
  on import.
- `examples/minimal` (one NixOS host, plain flake-parts) and `examples/lab-server`
  (phase 7) are evaluated on every commit, with `neusis` overridden to the working tree
  and their other inputs following neusis's lock. `examples/minimal` carries a small
  capability of its own, listed in `flake.neusis.modules`, with a test beside it; the
  same job runs the example's tests, so the harness in a consumer is exercised on every
  commit. The bot that moves pins covers the examples.

### 4.10 The CLI

**A core that dispatches.** `neusis <name> …` runs a built-in group, or else the
executable `neusis-<name>` found on `PATH` (D15). `neusis` alone lists the groups and
the extensions this machine has. An extension is any executable with that name that
answers `--help`; the first line of its help is its line in the listing. Shell, Go or
Python, the core does not care.

**Grouped by audience** (D16):

| Who | Command | From |
|-----|---------|------|
| Someone writing a fleet repo | `neusis repo init`, `repo add …`, `repo doctor`, `repo update` | the core; the only part in the download for people without Nix |
| An operator provisioning or comparing machines | `neusis machine install` (was `anywhere deploy`), `machine bootstrap`, `machine deploy` (were `cloud …`), `machine diff` (the comparison tool) | the `neusis-machine` extension, in a fleet repo's dev shell |
| A host's admin | `neusis builders …`, `neusis ts …`, `neusis update …`, `neusis notify`, `neusis smb …`, `neusis access …` | an extension each, installed by the capability when it is enabled |

**A capability owns its extension.** The extension's source and package sit in the
capability's directory, and the capability's module adds it to the system's or the
home's packages when enabled. So the CLI on a machine is the sum of what that machine
runs, and the two sets, system and home, need no wrapper to combine: both are on
`PATH`. `neusis.cli.enable` installs the core; a capability with an extension sets it.

What becomes what:

| Today | Becomes | Owner |
|-------|---------|-------|
| `neusis builders` (Go, built in) | `neusis-builders` | `builds` |
| `neusis-ts-authkey`, `-routes`, `-devices`, `neusis-ts-<profile>` | `neusis ts authkey\|routes\|devices\|switch <profile>` | `tailscale` |
| `neusis-switch-check`, `comin-watch`, `neusis-promote`, `neusis-follow` | `neusis update check\|watch\|promote\|follow` | `auto-update` |
| `neusis-notify` | `neusis notify` | `auto-update` |
| `smb-<mount>` | `neusis smb <mount> mount\|umount` | `smb-mount` |
| `neusis anywhere`, `neusis cloud` | `neusis machine …` | `core` |
| the comparison tool | `neusis machine diff` | `testing` |
| `nix run .#neusis-test` | `neusis test` (4.14) | `testing` |
| (new) | `neusis access list\|who <machine>\|why <user> <permission> <machine>` | `core` (access) |
| `lmb-quota` | `neusis lmb quota`, an extension shipped by rebelfleet | the fleet |

The shell programs stay shell; one is rewritten in Go only when it outgrows shell
*(proposed)*. A program that a unit runs (the auto-update hook, the disk alert, the
switch check called by comin, the follower from cron) is still called by its store path,
never through the dispatcher; the extension is the same program for a person. `gclb` and
`write-flake` are not neusis commands and stay as they are; `neusis-test` already is one
(4.14).

**Go layout.** One module, three programs: `cli/core` (dispatcher and the repo group),
`cli/machine`, `cli/builders`, sharing `internal/`. Each is its own Nix package.

**doctor evaluates** (D17). The consistency rules become assertions in the schema and a
list the lib computes (`flake.neusis.doctor`: severity, message, where). They run at
evaluation, so CI has them for free. `neusis repo doctor` runs `nix eval` on that list
and keeps only what Nix cannot know: the tools on the host, the state of git, the age of
the lock. `repo init` and `repo add` still work without Nix.

**No fleet names.** The stack, the bootstrap directory and the template source are
arguments or come from the repo the command runs in.

### 4.11 Tests and the proof of "nothing changed"

**The derivation comparison.** `notes/runs/RUN-20261222-qn161j/oracle.py` exports two
trees (a commit, a directory, or the working tree), evaluates each as a `path:` flake,
instantiates every `nixosConfigurations.*`, `darwinConfigurations.*` and
`homeConfigurations.*`, and compares them. Equal `drvPath` means the same system. When
they differ it rewrites the differing derivations with source and output paths replaced
by tokens and prints where the difference starts. In phase 0 it becomes a package of
neusis (`nix run .#fleet-diff -- <base> WORKTREE`, later `neusis machine diff`), so
rebelfleet can run it too. To fix when promoting it:

- A root present in only one tree is a failure (today it prints "ONLY IN" and exits 0),
  unless `--allow-missing <name>` names it.
- Compare `packages.<system>.*` as well by default. That covers the terranix stacks, the
  OCI image, kalam and the CLI, which phases 3 and 5 move and no system contains.
  `--checks` adds every `checks.<system>.*` for the end of a phase.
- `WORKTREE` refuses to run when an untracked, unignored file exists under an import
  root: it would silently compare a tree without it.
- Report a differing derivation that has a counterpart of the same name before one that
  is new (the run reported the new `hello` tarball rather than `system-path`).
- `--expect <file>`, a list of derivation names allowed to differ, for phase 6 and for
  the comparison across repositories.

Its limits, which the phases respect:

- The trees must be `path:` flakes. From a git checkout,
  `system.configurationRevision` differs by commit.
- It says nothing about a capability no machine uses. Those rest on their nix-unit
  tests, and the server capabilities of phase 7 on an example machine.

**The inert test.** For each class, the fixture with `<class>Modules.default` imported
has the same root derivation as the bare fixture. This is experiment 3's script as a
nix-unit test, comparing `drvPath` strings. It replaces the per-module "off by default"
tests that compare a chosen value.

**The library alone.** A CI job exports the tree, deletes `fleet/`, and runs T0 and T1
on what is left. (`dendritic.nix` imports `fleet/` only when the directory exists.) An
example that evaluates inside the full tree does not show this; the job does. It exists
from phase 5 until the fleet leaves, and after that it is simply the repo's CI.

**The ladder** stays T0 to T4, with one entry point, `neusis test` (4.14): T0 is
`neusis test`, T1 `neusis test --checks`, T2 and T3 `neusis test --checks --build`; T4
stays by hand. `nix flake check` keeps working as the run of everything. Tests sit
beside their sources and the harness finds them through import-tree.

### 4.12 The contract others read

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

### 4.13 Docs

One description of the layout, in `docs/architecture.md`. `AGENTS.md` keeps a short
map and the commands, each verified against the tree. `docs/overview.md` and
`modules/README.md` are merged into the architecture and removed. Appendix D gives the
disposition of every document.

### 4.14 The test harness

**A test file is its cases** (D21). The harness supplies the context, once per system,
and names the group after the file.

```nix
# modules/tailscale/tailscale.test.nix   ->   group "tailscale/tailscale"
{ self, ... }:
{
  tests = { t, pkgs, lib, ... }: {
    test-enabled-runs-the-daemon = {
      expr = (t.eval.nixos { modules = [ { neusis.tailscale.enable = true; } ]; })
        .services.tailscale.enable;
      expected = true;
    };
  };
}
```

`tests` is a flake-level option whose definitions the harness keeps with the file each
came from ([[EXP-20261222-szeftz]]: every one of today's 111 groups has exactly one
defining file). The group is that file's path under its import root, without
`.test.nix`; nix-unit takes a path as a group name. Nothing is named by hand, so a name
cannot drift from its place, and a path selects tests.

**One shape for the helpers** (D24). The context's `t`:

| Today | Becomes |
|-------|---------|
| `evalNixos { modules, system }`, `evalDarwin { modules, system }`, `evalHm { pkgs, modules }` | `t.eval.nixos`, `t.eval.darwin`, `t.eval.home`, each `{ modules, system ? … }` returning `config` |
| a machine assembled by hand in a test | `t.eval.machine <fixture machine>`, through `lib.modules.system`, as the builders would |
| registries and machines typed out in `_fixtures` | `t.eval.fleet { labs; users; }`, a fleet through the schema; `t.fixtures` is one small fleet written that way |
| `testPkgs` beside `pkgs` | one `pkgs` in the context, overlays applied |
| `failedAssertions`, `pkgNames`, `hasPkg` | the same, under `t` |
| `seededBuilders` | `t.builds.seeded`: a capability's test helper lives in its directory and reaches the context under the capability's name, since three test files of two other directories use this one |
| `mkVmTest pkgs { … }` | `t.vm { … }`; a VM test stays a check, in `<name>.vm.nix` beside its capability |
| (new) | `t.inert { class, modules }`, the inert case of 4.11 for any module list |

**One scheme for check names** (D24): `<kind>-<name>`, with a fixed list of kinds.

| Kind | What the check is | Today |
|------|-------------------|-------|
| `nixos`, `darwin`, `home` | a configuration builds | the same |
| `pkg` | a package builds | the same |
| `vm` | a NixOS VM test | the same |
| `stack` | a terranix stack validates | `tofu-validate-<stack>` |
| `run` | something is run and passes or fails: a program's own cases, a comparison | `gclb-cases`, `neusis-promote-cases`, `neusis-switch-check-cases`, `kalam-zero-headless…`, `auto-update-hook-darwin`, `kalam-zero-init-matches-x86_64-linux` |

`check-flake-file` is flake-file's own and keeps its name. The workflows that read a
renamed check change in the same commit (appendix B).

**The runner is `neusis test`** (D23): the executable `neusis-test`, which the CLI
finds as an extension. It is a script in a file of its own, with the sharding it has
today.

```
neusis test [PATH…]           eval tests whose group path starts with PATH
  --changed [BASE]            only what the change since BASE reaches (default: main)
  --checks [--build]          the checks: instantiate (T1), or build (T2, and T3 on Linux)
  --kind KIND                 with --checks, one kind (vm, pkg, stack, …)
  --system S   --jobs N       were NEUSIS_TEST_SYSTEM and NEUSIS_TEST_JOBS
  --list                      the groups and their files
```

**What `--changed` selects**, and it prints each choice with its reason:

- For eval tests, by location (D22), since a case is a value and has no derivation to
  compare. A changed test file: its group. Any other changed file in a capability's
  directory: that directory's groups, and the groups of every directory with a file
  that mentions the capability (`nixosModules.<name>`, `darwinModules.<name>`,
  `homeModules.<name>`, or an option under `neusis.<name>.`); a machine that enables it
  is such a file. A change under `core/`, `testing/` or `flake/`, or to the lock:
  everything. The inert test and the rule tests (M1, M6) always run.
- For checks, exactly: the comparison tool of 4.11 lists the checks whose derivation
  differs from the base, and only those are instantiated or built.

The first is a rule about files and can miss a dependency nobody mentions by name; the
second cannot miss. So `--changed` is for the loop while working, and CI and the end of
a phase run everything. [[EXP-20261222-szeftz]] is why it is worth having: a run costs
1.8 s before its first case, so a change inside one capability runs seconds of tests
where a full run takes a minute and a half.

**In a consumer.** `flakeModules.testing` (4.9) gives a fleet all of the above with its
own pins: the `tests` option, the context, the fixtures, `neusis test`, and the inert
case over `flake.neusis.modules`. In a fleet, a bump of the `neusis` input is a change
to the lock, so `--changed` runs everything, which is right.

**The heavy groups.** The OCI image's group takes 13 s for three cases, the four stack
groups 13 s, the five lib groups 19 s. Where a whole system is evaluated to compare a
few values, evaluate less; time before and after.

### 4.15 A capability grown in a fleet

A capability can start in a fleet and move into the library later (D20). The design
makes the move a change of place, not a rewrite, if the capability is written the
library's way from its first commit.

**Two kinds of fleet module.** Wiring that will never be library, because it exists to
connect the fleet's own services (saarthi-hub, nitya, sandhi), uses the fleet's own
option namespace (`rebelfleet.<name>`). A capability that could serve another lab is
written as a library capability that happens to live in the fleet, under
`neusis.<capability>` *(proposed)*. If neusis later ships a module of the same name,
the fleet's next lock bump fails with "option declared twice", which is loud and
immediate, and is the signal to move or rename.

**Its shape** is the library's (4.7): a directory `modules/fleet/<capability>/` holding
the module, its tests, its CLI extension, its packages. Rules M1 to M5 apply from the
start. M6 (no lab, host or person) is the one rule a fleet may break, and the less it
does, the less there is to do at the move: write site facts as options and set them in
the machine or in a `_common.nix`.

**What a fleet capability has**, the same as a library one:

- It is imported into every machine by being listed in `flake.neusis.modules`.
- It reads `config.neusis.lab` and `config.neusis.host`, and declares its permission in
  the access catalogue if it gives people something.
- Its tests sit beside it and run with the fleet's `neusis test`; being listed in
  `flake.neusis.modules` puts it under the inert test with no case written (4.14).
- Its extension is `neusis-<name>` on `PATH`.

**What it cannot do:** add a field to the lab's schema. It takes its data as its own
options. If it deserves a lab field, the library adds one when the capability moves,
with the default that reads it (4.4).

**Developing both repos together.** Point the fleet at a local checkout for the
command at hand: `--override-input neusis path:<checkout>`. The fleet's lock is not
committed in that state.

**The move.**

1. Ready when: it has run on at least one machine through a deploy cycle; it has
   tests; M6 holds.
2. In neusis: add the directory under `modules/`, with its tests and docs. The default
   sets and the inert test pick it up. An ADR if it is a decision.
3. In the fleet, two commits. First bump the `neusis` input to the commit just before
   the one that adds the capability, so that everything else the library changed since
   the last bump arrives on its own and is compared on its own. Then, in one commit:
   bump to the commit that adds it, delete the fleet's copy and its entry in
   `flake.neusis.modules`, keep the option values. One commit, because both copies
   present is the "declared twice" error.
4. The check: `neusis machine diff <before> WORKTREE` in the fleet, across the second
   commit, reports every root equal.

The check holds under one condition, which [[EXP-20261223-03nxx8]] shows from both
sides: the library's nixpkgs follows the fleet's
(`inputs.neusis.inputs.nixpkgs.follows = "nixpkgs"`). A package the capability builds
is built from the nixpkgs of the flake that defines it; with the `follows`, the machine
and the package are the same derivations after the move as before, and with the library
on its own pin both differ. The same goes for any other input the capability uses that
both flakes have, an upstream module's among them: the fleet makes the library's follow
its own, or the difference is expected and is listed with `--expect`.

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
   [[RUN-20261222-qn161j]], and a tree with a root removed), with the fixes of 4.11.
3. Record the baseline: every root's `drvPath` from an export of the starting commit,
   and the nix-unit case count.
4. Create the `PHS` pages for phases 1 to 10 and list them on the project page.

Check: `fleet-diff HEAD WORKTREE` equal; T0 and T1 pass; `yajna validate`.

### Phase 1: dead weight

Goal: nothing unused is left, and nothing changes.

1. Remove:
   - `lib/utils.nix`, with its two entries in `flakeModules.nix` and the call in
     `examples/external-flake/flake.nix`;
   - the user-builder aliases, with the test cases that exist only to call them
     (`hm-system-init.test.nix`, `neusisOS.test.nix`), each named in the commit;
   - `homeModules/claude-remote.nix`, `homeModules/_msgvault-sync.nix` and the comments
     that mention it;
   - `registry/users/{cslab,cslab_karkinos,all}.nix`;
   - the `features.flake` option and its CLI template;
   - `scripts/anywhere.py`, `docs/index.md`, the two `.keep` files.
2. Remove `templates/` and `modules/templates.nix`. The site's generator reads
   `neusis.templates`: change it on `gh-pages` in the same phase.
3. Move the finished specs to `docs/history/` with a status line each (appendix D).
   Before moving `cloud-terranix-plan.md`, fold its IAM policy and image-bake sections
   into `docs/cloud/tutorial.md`, which depends on them. Repoint the code comments that
   cite a moved file. `docs/porting.md` is cited from about twenty places; move it last.
4. Fix `tailscale` on darwin so that importing it changes nothing (F10). The likely
   cause is `environment.etc."resolver/ts.net".knownSha256Hashes = lib.mkIf cfg.enable …`
   (`agnosticModules/tailscale/tailscale.nix`, about line 383): the condition is on the
   value, so the `/etc` entry exists either way. Confirm before changing; add the darwin
   case to its test.

`old_modules/` is not touched here (D10).

Check: compare equal (rogue enables tailscale, so step 4 should leave it equal too; if
not, explain each line of the tool's output); T0, T1; case count with reasons.

### Phase 2: modules made uniform

Goal: rules M1 to M5 hold, and machine files hold no neusis imports.

One capability per commit. For each: convert platform dispatch to `_class`; let the
module import its upstream module; rename its namespace to `neusis.<capability>`; give
a config-only feature an `enable`; move tests to match; then drop the corresponding
imports from the machine files.

1. System modules, one at a time, starting with `disk-alert` (smallest) and ending with
   `auto-update` and `tailscale`.
2. Generic features into modules with an `enable` (list in 4.3). Three are too small or
   too personal to be modules and become lines in rogue's file: the font
   (`features/darwin/theme.nix`), the keyboard remap (`setup-keyboard.nix`), and the
   `darwin.defaults` aggregator, whose members rogue enables one by one. The list of
   third-party caches in `nix-settings` becomes a value rebelfleet sets.
3. Fleet-only features (saarthi-hub, nitya-server, nitya-token-probe,
   leoank-peer-relay, the three of sandhi) become modules with an `enable` under the
   fleet's own option namespace, not `neusis.` (4.15), exported as
   `nixosModules.*` or `darwinModules.*` and listed in a new option,
   `flake.neusis.modules.{nixos,darwin,home}`, which the builders import everywhere
   (4.6). Their files stay where they are until phase 5 moves them. The metrics
   features (`metrics-hub`, `metrics-hub-grafana-cloud`, `anvesana-monitor`) are
   library, not fleet (appendix A): they become modules with an `enable` like those of
   step 2 and join the default sets; what names a host or an account in them becomes an
   option ghost001 sets.
4. Home modules: `secrets` gets an ordinary `enable`; merge the option declarations the
   system and home `secrets` and `signing` share; the umbrellas import their tools from
   files and the 28 separate exports go; `terminal-velocity` gets an umbrella `enable`.
5. Add `<class>Modules.default` and the inert test. Make the builders import the
   default sets and `flake.neusis.modules`. The secrets set (4.3) stays one explicit
   import in each machine and bundle that uses secrets; so does mac-app-util. Remove
   every other neusis import from machines and bundles.
6. Replace specialArg `inputs` and `outputs` with closures everywhere (M5); give
   `nix-settings` its inputs as an option the builders fill; stop passing both
   specialArgs; drop `modulesSpecialArgs` from machines.

The lab-wiring features (the meshes, `distributed-builds`, `auto-update`) stay as they
are until phase 3; they only lose their imports of upstream modules.

Check after every commit: compare equal; T0. At the end: T1; the inert test passes for
all three classes; no machine file imports `self.nixosModules.*`,
`self.darwinModules.*` or an upstream module a neusis module needs, the secrets set
excepted.

### Phase 3: labs, and the lib in layers

Goal: the schema of 4.2, the context of 4.4, the lib of 4.6, and no feature left.

1. Add `flake.neusis.labs` and the derived `machines`. Fill anklab, cslab and lmb from
   today's registries, machine files and builder list. Keep
   `branch = "deploy/<group>"` set explicitly on anklab's groups: the branch names
   change at cutover, not here. cslab and lmb have no deploy group while the fleet is
   in neusis (4.8): their homes keep their own `home-update` branch setting. For this
   phase a lab's access is still the four role lists, by user name
   (`labs.<lab>.users.{admins,…}`); phase 4 replaces them.
2. Write the lib in its three layers (4.6) on the new schema: queries, module lists,
   evaluators; outputs and checks generated from the labs; the context module;
   `system.configurationRevision` from the building flake, with its test;
   `homeStateVersion` from the lab in the one place that needs it. `ciMatrix` iterates
   over labs and accepts a home-only machine. Rebuild `mkOciBaseImage`, the VM test
   helper and `curiosity-live` on `lib.modules.system`. In the harness: the fixtures
   become one small fleet written through the schema, and a fixture machine is
   evaluated through the module lists (4.14); the hand-typed machines and registries in
   `_fixtures` go. The context `t` does not exist until phase 5, so here the two are
   functions of today's `lib.tests` (`evalFleet`, `evalMachine`) and take their final
   names, `t.eval.fleet` and `t.eval.machine`, with the others.
3. Move each lab-wiring feature into defaults (table in 4.4), one capability per
   commit, deleting the feature. Move the secret paths they declared into the lab
   entry. The builders now add the secrets set for a lab that declares `secrets`;
   remove the explicit imports of phase 2.
4. Flatten users: `bundles`, `homes`.
5. Delete `registry/`, the `flake.neusis.features` option, `modules/deploy.nix`, and
   what is left of `features/` except the fleet-only modules of phase 2 step 3. Update
   the CI workflows to iterate over labs instead of naming anklab. Update the CLI's
   schema extraction and `schema.json` (`doctor` is rewritten in phase 6; until then it
   may report nothing for the new schema, say so in its output).
6. `users/ank`: take `ank.host.name` from `neusis.host.name`; collapse the repeated
   `everywhere` lists.

Check after every commit: compare equal; T0. At the end: T1; `gates.yml` and
`promote.yml` produce the same matrix and the same promotion plan as before (run their
`nix eval` expressions before and after and diff the JSON); grep finds no lab name
under `modules/` outside `labs/`, `users/`, the fleet-only modules and fixtures.

### Phase 4: access

Goal: the model of 4.5, with today's accounts coming out of it unchanged.

1. The permission catalogue as an option, with the accounts module's own permissions
   (`login`, `sudo`, `input`, `network`) and `nix-trusted` in `nix`.
2. `labs.<lab>.access` in the schema; `lib.access.decide` and `matrix`; the schema
   errors and the invariants of 4.5 as assertions.
3. The accounts module built from decisions: who has an account, its groups (those the
   machine declares), a closed account for a forbidden `login`.
4. Express today's fleet: anklab, cslab and lmb each bind `ank` to a role that gives
   what admin gives now. Delete `labs.<lab>.users` and the role catalogue in the lib.
5. The Cedar check: export, `cedar validate`, `cedar authorize` over the fixtures'
   matrix against the resolver. A pinned matrix for the fixtures as a nix-unit test.
6. Fixtures gain the cases [[EXP-20261222-s1waj4]] found unhandled: two bindings for
   one user on one machine (the union, by design), a forbid over a permit, a user
   permitted on one machine of a lab and not another.

Check: compare. Equal is expected, because NixOS already ignored the groups a machine
lacks; if a root differs, the difference must be exactly those names leaving
`extraGroups`, shown from the tool's output. T0, T1; the Cedar check passes.

### Phase 5: layout, and the fleet staged apart

Goal: the tree of 4.7, and the fleet separated inside this repo so that leaving is a
copy.

1. The harness first (4.14): the flake-level `tests` option that keeps each
   definition's file, the context (`t`, one `pkgs`, `lib`), groups named by path,
   `t.eval.nixos`, `.darwin` and `.home` in one shape, `t.inert`, `t.vm`. Until the last
   test file is rewritten it also accepts today's `perSystem.tests.<group>` and helper
   names; then those are removed.
2. Move the library into capability directories, tests beside sources. Two commits per
   capability. The first moves: it changes paths and the relative paths inside the
   moved files, nothing else. The second rewrites that capability's test files to the
   cases-only shape with the new helper names. Case names do not change and the case
   count is the same before and after; say both in the commit. `seededBuilders` moves
   stays a helper, defined in `builds/` and reached as `t.builds.seeded`.
3. Move the fleet into a second import root, `fleet/`, with the layout of 4.8:
   labs, `users/ank`, fleet-only modules (a directory per capability, its tests beside
   it, as in the library), infra stacks, `secrets/`. The generated `flake.nix` imports
   both roots (`flake-file.outputs` in `dendritic.nix`), the second only when it exists.
4. Strip personal defaults from library modules into `fleet/users/ank` (F5), and move
   library-shaped code out of the fleet: the three `neusis-ts-*` programs join the
   tailscale capability; `comin-watch` joins auto-update.
5. Rewrite `flakeModules` as in 4.9, `flakeModules.testing` among them. Replace both
   examples with `examples/minimal`, which carries a capability of its own with a test;
   add the job that evaluates the example and runs its tests (with the runner package
   the harness has today; it becomes `neusis test` in phase 6); extend `move-pins.sh`
   to cover `examples/`.
6. Add the test for M6 and the "library alone" CI job (4.11).
7. Rename the checks to the one scheme of 4.14 (`stack-<stack>`, `run-<name>`), and
   the workflows that read them (`tests.yml`, `kalam-zero-release.yml`) in the same
   commit.

Check after every commit: compare equal; T0. At the end: T1; the example check and the
library-alone job pass; M6's grep is clean.

### Phase 6: the CLI

Goal: the CLI of 4.10. This phase renames programs, so machines change: before
starting, write the list of derivations expected to differ (the renamed tools, the
package sets and units that name them) and compare with `--expect`.

1. The dispatcher, the listing, and the three Go programs (`core`, `machine`,
   `builders`) from today's commands. Old command names are not kept (D1).
2. The shell programs become extensions, one capability per commit (table in 4.10).
   Each capability installs its extension when enabled, and `neusis.cli.enable` the
   core. `neusis update promote` gains what the home-only labs' groups need (4.8): a
   gate per group from its `ci`, every key qualified by lab, signers from the group's
   lab; `neusis-promote-cases` gains two labs with a group of the same name, and an
   ungated group beside a gated one. The first promotion run after this finds no soak
   record under the new keys, so `stable` waits one more soak period: tell Ank before
   it merges.
3. `neusis access`, reading `lib.access.matrix`.
4. `neusis test` (4.14): the runner as a script in its own file, selecting by path,
   `--changed` by the rule of D22 and, for checks, by the comparison tool; `--checks`,
   `--kind`, `--list`. The selection rule has cases of its own: a small tree, a set of
   changed files, the groups expected. Then the heavy groups: time the six slowest,
   evaluate less where a whole system is built to compare a few values, time again.
5. doctor: the checks as schema assertions and `flake.neusis.doctor`; delete the
   regular expressions; `neusis repo doctor` on `nix eval`.
6. Scaffolds on the new schema (`flake.neusis.labs`, an `access` block, secrets wiring
   that works in a plain flake-parts repo). A CI test runs `neusis repo init` and each
   `repo add` into a temporary directory and evaluates the result.
7. The fleet's names out of the CLI (4.10). The release for people without Nix builds
   the core only: `cli/.goreleaser.yaml`, `cli-release.yml` and `cli/install.sh` follow
   the new layout. Release the CLI with the scaffold change (4.12).

Check: compare with `--expect`, nothing outside the list differs; T0, T1; the scaffold
test; on rogue, after Ank switches, `neusis` lists the extensions of what rogue runs.

### Phase 7: server capabilities, then `old_modules/` goes

Goal: a server like oppy can be configured from the library alone (D10, D11).

Appendix C is the port list: seventeen capabilities, with sources, sizes and the points
that need Ank. For each:

1. Read the lab repo's current version (`carpenter-shen-lab/neusis`) and the
   `old_modules/` version. Port the lab's; note in the commit what `old_modules/` had
   that the lab dropped.
2. Write it by rules M1 to M6: site facts (disk serials, MAC addresses, addresses, group
   ids, driver versions) become options with no default. A capability that gives people
   something declares its permission (4.5): `containers`, `virt`, `data`, `ipmi`.
3. Tests beside it. A VM test where one can run: ZFS, the lab data layout, accounts from
   an access block with a forbid. GPU cannot.
4. Items marked "decision" in appendix C: ask Ank with the options, do not port blind.

Then `examples/lab-server`: a multi-user GPU server with ZFS on disko, the lab data
layout, an access block with three roles and a closed account, metrics exporters, built
only from library modules, with made-up site data, and evaluated by a check.

Its acceptance is a parity table, made as an experiment (a run with a script, nothing
site-specific committed to neusis): the script evaluates the lab repo's
`nixosConfigurations.oppy`, reads oppy's site data out of that evaluation into a
temporary file, builds the example with it, and compares a fixed list of option values
(kernel modules and parameters, enabled services, ZFS datasets and their properties,
groups, exported filesystems, firewall), each difference explained.
[[EXP-20261222-s1wbqp]] shows the lab repo evaluating from rogue (about four minutes),
so the table is made from evaluated values.

Last, with Ank's go-ahead: remove `old_modules/` and `.gitmodules`. The `v1` branch and
tag keep them. Say in the commit that four oppy secrets (`slack_webhook`, `alloy_key`,
`tsauthkey`, the bootstrap host key) leave the tree with it.

Check: T0, T1, the VM tests on spirit or oppy; compare equal (no existing machine uses
any of it); the parity table reviewed by Ank.

### Phase 8: rebelfleet is built

Goal: `rebelfleet` `main` builds the same fleet. No machine follows it yet.

Ank first: rename `master` to `v1`, make the repo private, create an empty `main`.

1. Run the experiments of section 6 that this phase names, before the step each guards.
2. `neusis repo init` the repo with the CLI released in phase 6. Whenever the scaffold
   is wrong, fix it in neusis, not by hand in rebelfleet. Import
   `flakeModules.testing`: rebelfleet's T0 is the harness run on its own tests.
3. rebelfleet's inputs first. Its lock starts from neusis's: the same revision for
   every input both have. And neusis's inputs follow rebelfleet's where both have one
   (`inputs.neusis.inputs.nixpkgs.follows = "nixpkgs"`, and likewise home-manager,
   nix-darwin and the rest): a package neusis builds is otherwise built from neusis's
   pin, and the fleet would not come out as it is today
   ([[EXP-20261223-03nxx8]]).
4. Copy `fleet/` from neusis into the layout of 4.8. Set `repo.url` and drop the
   explicit `branch` overrides, so branches become `deploy/<lab>/<group>`. Create the
   `canary` groups of cslab and lmb (D19) and let their homes take the branch from the
   group.
5. `yajna init project` there. Move the fleet's runbooks and ADRs (appendix D), with a
   table mapping old ADR numbers to new ones, and link the two notebooks through
   `[repos]`. Write rebelfleet's `AGENTS.md` and correct the agent-harness guidelines
   file for the fleet's new home (first versions; phase 10 step 6 has what they say).
6. Secrets: copy `.age` sources, rekeyed files and bootstrap keys. `agenix rekey` must
   then change nothing; if it wants to, stop: rekeying is Ank's.
7. Cloud stacks and their encrypted state. The first `plan -detailed-exitcode` on each
   must exit 0; Ank runs it.
8. CI: the gates, promotion and input-update workflows, on self-hosted runners (D12),
   iterating over labs. The GitHub App is installed on rebelfleet and its three secrets
   set, by Ank.
9. Everything that reads the repository, made to read a private one. There are four
   readers, not one:
   - comin on each system, with a read credential as a secret;
   - the home follower's `git ls-remote` and `git fetch`, with a credential as a home
     secret;
   - the home follower's build, which today runs `nix build github:…/<rev>`: build from
     the commit the follower has already fetched instead, so no Nix access token is
     needed on seven hosts;
   - the switch check, which calls GitHub's compare API without credentials and would
     refuse every manual switch on a private repository, the first cutover command
     included: give it the credential, or decide ancestry from a local fetch.

Check: T0 and T1 in rebelfleet; `fleet-diff <neusis export> <rebelfleet export>
--expect cutover-expected.txt`, where the expected file lists each derivation allowed to
differ and why (the flake registry now has `neusis` as an input; the follower's URL and
branch names; the credential files). Everything else equal. Ank reads the expected
list.

### Phase 9: cutover

Goal: every machine and home follows rebelfleet. Ank runs every command here; the
implementer writes the runbook in `rebelfleet/docs/` and checks each result.

1. Create the deploy branches in rebelfleet at a signed commit.
2. rogue: `darwin-rebuild switch --flake <rebelfleet>#rogue`. Check that the agents'
   global instructions on rogue now name rebelfleet, that the switch check lets it
   through, that comin now polls rebelfleet, that the next commit there
   deploys, that `system.configurationRevision` is rebelfleet's commit, and that
   secrets decrypt.
3. curiosity, then ghost001 (from the rebelfleet checkout, the way the cloud tutorial
   deploys it), then the homes on the cslab servers and the sparks.
4. Soak for a week. Rollback at any point is the previous generation, which still
   follows neusis; so neusis's `deploy/*` and `testing-*` branches stay untouched until
   the soak ends.
5. In neusis: remove `fleet/`, the fleet workflows and the fleet docs; Ank deletes the
   old deploy and testing branches.
6. Write, in rebelfleet's runbook, the list of every secret that was published in
   neusis (`.age` sources and rekeyed files, by name and what it opens), for Ank's
   rotation (D18).

Check: each host's follower reports the rebelfleet commit; `neusis` T0 and T1 pass with
the fleet gone.

### Phase 10: the library on its own

Goal: a newcomer, human or agent, can use and change neusis from its docs.

1. Docs by appendix D. One layout description. `docs/testing.md` split into a reference
   and history. The site's navigation lists every ADR and the runbooks that stay.
2. `docs/architecture.md` describes the design of section 4; ADR-0002, 0003, 0004, 0005
   and 0007 are marked superseded in part by the new records.
3. neusis CI: library tests, the example checks, the scaffold test, the Cedar check.
   Nothing about machines.
4. Fold what rebelfleet taught back: every place the fleet had to work around the
   library is a library issue, fixed here or written down as an open question. A fleet
   capability that has earned it moves into the library by the procedure of 4.15.
5. A tutorial, *Growing a capability*, in `docs/`: the shape, the rules, developing the
   two repos together, and the move, from 4.15.
6. The three instruction files agents read (D25), each checked line by line against the
   finished state, every command in them run once:
   - **neusis `AGENTS.md`**: a library. Each phase has kept its lines true (see the
     rules for the implementer); this is the rewrite as a whole. The layout of 4.7, the rules M1 to M6, how to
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

Check: T0, T1; the scaffold test; a fresh agent given only `AGENTS.md` and
`docs/architecture.md` can say where to add a capability and how to test it, and a
fresh agent on rogue, given only its global instructions, names rebelfleet as the place
to change a dotfile and neusis as the place to change what a module does (use the
pre-reviewer for both).

### Later: access to other resources

A separate plan after the migration (D13). The model of 4.5 gains resource types beyond
machines (a secret, a builder, a cache, a tailnet), attributes on principals and
resources, and conditions. At that point the Nix resolver is no longer enough, and the
source of truth moves to Cedar policies. The open design question for that plan, with an
experiment before it is answered: how decisions reach Nix evaluation. The candidate is a
decision file generated by `cedar` ahead of evaluation and checked for freshness in CI,
the way `flake.nix` is generated by flake-file; the alternative, calling cedar during
evaluation, needs import from derivation and breaks `--no-build` checks. What phase 4
must not do, so that this stays open: put meaning into the Nix resolver that Cedar
cannot express. The Cedar check enforces that.

## 6. Experiments still to run

Each rests on something nobody has checked. Create the `EXP` page and a run with a
script before probing, as the eleven above were. They need tokens or machines that are
Ank's to provide.

| Before | Question | What a negative result changes |
|--------|----------|--------------------------------|
| Phase 8 step 9 | Does comin 0.15 follow a private GitHub repository with `auth.access_token_path` on NixOS and on darwin, with signature checks unchanged? What kind of token: a fine-grained read-only one, or a deploy key over ssh? | A deploy key and an ssh remote, or rebelfleet stays public. |
| Phase 8 step 9 | Can the home follower read a private repository (cron on a spark, a user timer on a cslab server) with a credential held as a home agenix secret, and build from what it fetched without a Nix access token? | A read-only public mirror of the deploy branches, or those homes are switched by hand. |
| Phase 8 step 9 | Does the switch check pass on a private repository once it has a credential or uses a local fetch, including for a commit not yet on a deploy branch? | The check is skipped for the cutover switch only, by a flag Ank passes. |
| Phase 8 step 8 | A self-hosted runner on ghost001 (arm, four cores): does it build `nixos-ghost001` and the x86_64 home checks through the remote builders in acceptable time, and where does darwin build? rogue is a laptop. | rogue is left out of CI like curiosity (it is the canary and builds itself), or a runner runs on rogue while it is awake. |
| Phase 8 step 6 | Does `agenix rekey` in rebelfleet, with the files at their new paths, leave every rekeyed file as it is? | Ank rekeys once, and the comparison's expected list gains the secrets. |
| Phase 2 step 5 | Do the upstream modules stay inert when all are imported together, beside the neusis modules that configure them? (Experiments 3 and 4 tried them one at a time.) | The one that reacts stays an import by name. |
| *Later* | How does a Cedar decision reach Nix evaluation: a generated decision file, or cedar at evaluation time? | See *Later* in section 5. |

## 7. Risks

- **A private rebelfleet does not make the fleet private.** neusis is public, and its
  history keeps every machine file, host name and encrypted secret up to the cutover.
  Ank accepts this (D18): no history rewrite, and he rotates his secrets afterwards. The
  rotation is his, after the cutover; rebelfleet's runbook lists every secret that was
  ever in neusis, so none is missed.
- **A private repository has four readers on every host** (phase 8 step 9). Missing one
  shows up at the cutover, on a live machine.
- **A long refactor under a moving `main`.** Mitigation: phases 1 to 5 are sequences of
  small commits that each compare equal, so any prefix can be merged.
- **Self-hosted runners are new infrastructure.** The fleet has no x86_64 machine of its
  own; the x86 builders are cslab's servers, whose systems the lab manages.
- **Equality is silent about unused code.** Phase 7's modules are used by no machine of
  Ank's. Their tests and the example are all that holds them.
- **The access model changes who has an account.** Equal derivations for today's fleet
  prove it for one user on three machines. The fixtures and the Cedar check carry the
  rest; a lab with many users should read `neusis access list` before its first switch.
- **Released CLI binaries read templates from `main`.** See 4.12.
- **The docs site is generated on another branch** and breaks when paths it reads move.
- **Lab users are people.** The mechanism is ported; the fourteen cslab users and their
  keys are the lab's and are not copied into either repo.

## 8. Not doing

- A lab-level module applied to every machine of a lab: a `_common.nix` imported by
  three machine files does it without schema.
- Reusable GitHub workflows shipped by the library: worth doing when a second fleet
  wants the pipeline; until then rebelfleet owns its workflows.
- Rewriting the shell extensions in Go, or any change to kalam beyond moving its
  directory.
- Access on darwin beyond nix trust: nix-darwin does not manage the accounts the fleet
  has there.
- Changing an ADR from `proposed` to `accepted`: that is Ank's. Seventeen are
  `proposed`, and at least seven of those are implemented (0019, 0026, 0028, 0032, 0033,
  0034, 0037).
- Rewriting neusis's history (D18).

## Appendix A: where each file goes

| Today | Phase | Destination |
|-------|-------|-------------|
| `modules/dendritic.nix`, `system-pkgs.nix`, `overlays.nix`, `features/flake/{shell,agenix-rekey,terranix,_terranix-defaults}.nix` | 5 | `modules/flake/` (terranix defaults join `cloud/`) |
| `modules/features/flake/fresh-apps.nix` | 5 | fleet: an input beside its only user, `users/ank/_packages.nix` |
| `modules/flakeModules.nix`, `lib/neusis-options.nix`, `lib/neusisOS.nix`, `agnosticModules/{hm-system-init,re-export-all}.nix`, `deploy.nix`, `tests/machines/checks.nix` | 3 to 5 | `modules/core/` |
| `agnosticModules/auto-update.nix`, `lib/auto-update.nix`, `features/agnostic/auto-update.nix`, `homeModules/home-update.nix`, `homeModules/_home-follow/`, `packages/neusis-{promote,switch-check,notify}/` | 2 to 6 | `modules/auto-update/`; the feature becomes defaults; the programs become the `update` and `notify` extensions |
| `agnosticModules/build-{client,server}.nix`, `features/agnostic/distributed-builds.nix`, `features/darwin/linux-builder.nix`, `cli/cmd/builders.go` | 2 to 6 | `modules/builds/`, with the `builders` extension |
| `agnosticModules/attic.nix` | 5 | `modules/cache/` |
| `agnosticModules/secrets.nix`, `homeModules/secrets.nix`, `lib/agenix-generators.nix` | 2, 3, 5 | `modules/secrets/` |
| `agnosticModules/signing.nix`, `homeModules/signing.nix`, `lib/darwin-signing.nix` | 2, 5 | `modules/signing/` |
| `agnosticModules/tailscale/`, `features/agnostic/{ank,anklab,cslab}_mesh.nix`, the `neusis-ts-*` programs in `users/ank/services/tailnet-admin.nix` | 2 to 6 | `modules/tailscale/`; the meshes become `labs.<lab>.tailnets`; the programs become the `ts` extension |
| `agnosticModules/{kanata,smb-mount,disk-alert,cloudflare-tunnel}` | 5 | a directory each; `features/darwin/setup-keyboard.nix` becomes lines in rogue (phase 2) |
| `features/agnostic/{nix-settings,nix-pkgs}.nix` | 2, 5 | `modules/nix/`; the list of third-party caches moves to the fleet |
| `features/agnostic/remote-access.nix` | 2, 5 | `modules/remote-access/` |
| `features/darwin/{system-defaults,nix-homebrew,theme,default}.nix` | 2, 5 | `modules/darwin-defaults/`, `modules/homebrew/` (taps become data in the fleet); the font and the aggregator become lines in rogue |
| `terranixModules/`, `features/nixos/oci-guest.nix`, `lib/cloud.nix`, `images/oci-base.nix` | 5 | `modules/cloud/` |
| `features/nixos/metrics-hub{,-grafana-cloud}.nix`, `features/agnostic/anvesana-monitor.nix` | 2, 5, 7 | modules with an `enable` in phase 2; `modules/metrics/` in phase 5, joined by the exporters of phase 7 |
| `features/nixos/{saarthi-hub,nitya-server,nitya-token-probe,leoank-peer-relay}.nix`, the system parts of `users/ank/services/sandhi.nix` | 2, 5 | modules with an `enable`, listed in `flake.neusis.modules` (phase 2); `fleet/` (phase 5) |
| `homeModules/<name>` (the rest) | 5 | `modules/<name>/`, personal defaults to `users/ank` |
| `features/hm/mac-app-util.nix` | 2, 5 | `modules/mac-app-util/`, imported by name |
| `packages/kalam/`, `lib/kalam.nix`, `lib/_kalam/` | 5 | `modules/kalam/` |
| `packages/gclb/` | 5 | `modules/supercharged-git/` |
| `packages/neusis-cli/`, `cli/` | 6 | three programs; the core's package in `modules/core/` |
| `modules/tests/harness.nix`, `_fixtures/`, `vm/` | 5 | `modules/testing/`; VM tests beside their capability |
| `registry/`, `machines/`, `users/`, `infra/`, `secrets/`, root `infra/` | 3, 5, 8 | labs (phase 3), `fleet/` (phase 5), rebelfleet (phase 8) |
| `scripts/reprovision-ghost001.sh` | 8 | rebelfleet |
| `scripts/nix-file-cache-prune.py` | 8 | rebelfleet, with `docs/lmb/` |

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
| `.github/workflows/cli-release.yml`, `cli/.goreleaser.yaml`, `cli/install.sh` | one binary, `neusis`, built from the root of `cli/` and published on a `v*` tag; phase 6 makes three programs and the download carries the core only |
| `.github/workflows/gates.yml` | `neusis.lib.autoUpdate.ciMatrix`, `neusis.registry.deployGroups.anklab`, `checks.<system>.<name>` |
| `.github/workflows/promote.yml` | `neusis.registry.deployGroups.anklab` (`branch`, `after`, `soakHours`, `machines[].hostname`, `.system`), `.#neusis-promote` |
| `.github/workflows/tests.yml` | `.#neusis-test`, `NEUSIS_TEST_SYSTEM`, `pkg-*`, `neusis-promote-cases`, `neusis-switch-check-cases`, `kalam-zero-headless*`, `vm-*`; phase 5 step 7 renames the `-cases` and `kalam-zero-headless` checks to `run-*`, phase 6 step 4 turns the environment variable into a flag |
| `.github/workflows/kalam-zero-release.yml` | the kalam checks (renamed `run-*` in phase 5 step 7), `packages.x86_64-linux.kalam-zero-init` |
| `.github/scripts/alert.sh`, `move-pins.sh` | `.#neusis-notify`; `modules/*.nix`, `cli/internal/wizard/wizard.go`, `.#write-flake` |
| `gh-pages`: `gen/{meta,options}.nix`, `gen/cli/default.nix`, `nav.md` | `neusis.neusis.lib.*`, `neusis.templates`, `neusis.packages.<system>.*.meta`, `neusis.homeModules`, `neusis.darwinModules`, `neusis.inputs.{home-manager,agenix,agenix-rekey}`, `modules/lib/neusis-options.nix`, every `docs/**/*.md` |
| The builders and the gates | check names `nixos-<host>`, `darwin-<host>`, `home-<user>@<host>`; branches `deploy/<group>`, `testing-<host>` |
| Units and hooks on the hosts | the store paths of `neusis-switch-check`, `neusis-notify`, `neusis-follow`; `neusis-switch-check` calls `api.github.com/repos/<repo>/compare`; `home-update` runs `nix build <flake>/<rev>` |
| Code comments in about 19 files | section numbers of `docs/auto-update-spec.md` |

## Appendix C: server capabilities to port

Source: the lab repo first (D11); the `old_modules/` paths are where each began. Sizes:
S under 50 lines, M under 200, L more.

| Capability | From `old_modules/` | Size | Decision for Ank |
|------------|--------------------|------|------------------|
| server-base | `machines/common/{system,nosleep,us_eng,networking,ssh}.nix` | S | v1 turns the firewall off (the lab has it on now) and allows root and password ssh; timezone is fixed to New York |
| admin-sudo | `machines/common/sudo.nix` | S | none; its rules become the effect of a permission |
| gpu-nvidia | `machines/common/gpu/{nvidia_dc,nvidia}.nix`, `oppy/system.nix` | M | v1 pins the driver to 565.57.01 (the lab runs 580.159.03); `open = false`; the fabric manager override is specific to one card |
| containers-virt | `machines/common/virtualization.nix` | S to M | v1 has `amd_iommu=off` (the lab runs `amd_iommu=on iommu=pt`); files owned by `ank`; looking-glass leftovers |
| zfs-storage | `modules/nixos/zfs.nix`, both `boot.nix` | S | forced import; `zpool import -fa` at activation; karkinos' `chmod 0777 -R` |
| disko-layouts | `oppy/deployment/disko.nix`, `karkinos/disko.nix` | M | both are stripes with disk serials written in; port as one layout taking disks, raid mode and datasets |
| lab-data-layout | `modules/nixos/cslab-infrastructure.nix` and its test script | M | group name and id; take users from the access model, not a file path |
| lab-users | `users/cslab*.nix`, `homes/common/{home_manager,gpu_tools}.nix` | M | the access block in the example, and a generic lab-user home bundle; the people stay in the lab's repo |
| lab-policy | `modules/nixos/cslab-monitoring.nix`, `cslab-scripts/` | M | the weekly `wheel` audit is replaced by the access matrix; the quota check and the offboarding script remain; Slack webhook, or `neusis notify` |
| server-metrics | the exporter parts of `modules/nixos/monitoring.nix` | M to L | do not port whole: Grafana's admin password is written to the store; add exporters (node, GPU, ZFS, IPMI) and scrape them from the metrics hub |
| ipmi | `oppy/services.nix`, `oppy/packages.nix` | S | none |
| server-networking | `oppy/network.nix`, `modules/nixos/bonding.nix` | M | every address and MAC becomes an option |
| nfs-exports | `oppy/services.nix` | S | peers, idmap domain, squash ids are site facts |
| ollama | `oppy/ollama.nix`, `karkinos/misc.nix` | S | listens on all addresses with no firewall |
| installer-images | `pkgs/kexec_tailscale.nix`, `oppy/system.nix`, `*/vm.nix` | M | nixos-generators or nixpkgs' own image builders; an image is `lib.modules.system` plus an image module |
| desktop-on-server | `karkinos/misc.nix`, `modules/nixos/sunshine.nix`, `common/pipewire.nix` | S | optional; upstream `services.sunshine` instead of the wrapper |
| server VM test | the idea of `flakeModules/checks/machines/oppy.nix` | S to M | none |

Not ported, with the reason: netbird (never wired, needs a library that is gone),
nvidia-vgpu (unused, wrong package file), xilinx and intel-fpgas (cannot evaluate), the
router, guacamole, vncserver and open-webui experiments, empty stubs, `chiral` (WSL; only
if a WSL host is wanted), and everything v2 already has.

Also found: v1's tailscale set `TimeoutStartSec=30s` on the autoconnect unit and v2 does
not. Check whether the lab repo still carries it before deciding. And spirit was never
in v1; the lab's repo has it.

## Appendix D: documents

| Document | Disposition |
|----------|-------------|
| `README.md` | keep; layout section points to the architecture |
| `AGENTS.md` | rewrite as a library's (phase 10 step 6); three directories it names do not exist, the dev shell contents are wrong, `/etc/nix/machines` is stale, day-2 for ghost001 is comin, not `neusis cloud deploy` |
| `docs/overview.md`, `modules/README.md` | merge into `docs/architecture.md`, remove |
| `docs/architecture.md` | rewrite to section 4 |
| `docs/testing.md` | split: reference (quick start, the ladder, conventions) and history |
| `docs/cache.md`, `darwin-signing.md`, `darwin-locked-store-apps.md`, `kalam/*`, the five module tutorials | keep (add `tools.antigravity` to the agent-harness tutorial) |
| `docs/future-considerations.md` | remove: its one item, roles as options, is done by 4.5 |
| `docs/auto-update-spec.md` | keep as the design, since code cites its sections; fix the cache section (`features.agnostic.neusis-cache` never existed), the comin version, the group example |
| `docs/auto-update-guide.md`, `github-bot-setup.md` | rebelfleet; fix canary membership, comin version, standalone homes, the "nothing reads these yet" line |
| `docs/cloud/tutorial.md` | split: the library's part stays (modules, base image, bootstrap), the fleet's runbook moves; fix module count, builders, the grafana stack |
| `docs/curiosity-install.md`, `docs/lmb/*`, `docs/mail/aerc.md` | rebelfleet; `compute.md` lists sparks 1, 2, 4, 5 where the registry has 1, 3, 4, 5 |
| `docs/porting.md`, `cloud-terranix-{spec,plan,progress}.md`, `attic-cache-setup.md`, `tailmux-proxy-{spec,agent-prompt}.md`, `ank/shortcuts.md` | `docs/history/` with a status line |
| `docs/index.md` | remove (empty) |
| `docs/cleanup.md` | Ank's prompt for this plan, untracked; every `docs/**/*.md` is published by the site, so keep it out of git or move it under `notes/` |
| `docs/decisions/` | library ADRs stay; fleet ADRs (0008, 0011 to 0014, 0019 to 0037 where they concern machines) are copied to rebelfleet with a number map and stay here as history; README row for 0014 corrected; site navigation lists them all |
| `cli/README.md`, `cli/docs/` | rewrite for the core, the groups and the extension contract (phase 6) |
| `modules/homeModules/agent-harness/AGENTS.md` | the guidelines installed on every machine: its *Nix Everywhere* section is corrected for rebelfleet before the cutover and verified in phase 10 step 6; its personal sections are Ank's default in `users/ank` from phase 5 |
| rebelfleet `AGENTS.md` | new, from rebelfleet's first commit (phase 8), verified in phase 10 step 6 |
| `old_modules/README.md` | goes with the tree |

## Appendix E: ADRs to write in phase 0

| ADR | Decision | Status | Supersedes |
|-----|----------|--------|-----------|
| next | neusis is a library; the fleet lives in rebelfleet; its published history stays as it is (D1, D2, D3, D18) | accepted | the "library as well as a fleet" goal in the architecture |
| next | A lab owns its machines, access, deploy groups, signers, builders, tailnets and secrets, under `flake.neusis.labs` (D4, D5) | accepted | the registry part of ADR-0003 |
| next | The library is laid out by capability, with tests beside the code (D6) | accepted | "names carry no meaning" in ADR-0002; the mirrored tree in ADR-0007 |
| next | The builders import every neusis module; a module is inert until enabled, and a test holds that (D7, experiments 3 and 4) | accepted | features in ADR-0005 |
| next | Access is a model of users, permissions and machines with permits and forbids, in Cedar's terms, resolved in Nix for accounts and checked against cedar; other resources are a later phase (D13, [[EXP-20261222-s1wb5g]]) | accepted; the catalogue and the checks proposed | roles in ADR-0003; `docs/future-considerations.md` |
| next | The lib is three layers: queries, module lists, evaluators (D14) | accepted; the function names proposed | |
| next | The CLI is a core that dispatches to `neusis-<name>` on `PATH`; a capability owns its extension; commands are grouped by audience; doctor evaluates (D15, D16, D17) | accepted | |
| next | A module picks its platform parts from `_class` and imports its own upstream module (experiment 1) | proposed | ADR-0004 |
| next | A lab's wiring is option defaults read from `neusis.lab` and `neusis.host`; features go | proposed | features in ADR-0005 |
| next | A refactor step is proven by derivation equality (experiment 2) | proposed | extends ADR-0007 |
| next | One option namespace per capability, `neusis.<capability>` (4.3) | proposed | |
| next | Library code closes over its own flake; flakeModules take the neusis flake as an argument; a consumer owns three pins (4.6, 4.9, [[EXP-20261222-s1wat4]]) | proposed | |
| next | v1's server capabilities are ported from the lab's repo, then `old_modules/` is removed (D9 to D11) | accepted | ADR-0009 in part |
| rebelfleet 0001 | A project notebook of its own (D8) | accepted | |
| rebelfleet 0002 | Private repository; four readers hold a read credential or stop needing one; gates on self-hosted runners (D3, D12) | accepted, details after the experiments | ADR-0012 and 0013 in part |
| next | The test harness: a test file is its cases, groups are named by path, one shape for the evaluators and one scheme for check names, `neusis test` with selection by location for eval tests and by derivation for checks (D21 to D24, [[EXP-20261222-szeftz]]) | accepted | conventions in ADR-0007 |
| next | A capability may be grown in a fleet and moved into the library: the harness is exported, `neusis.<capability>` is for modules that follow the library's rules wherever they live, and the move is proven by equal derivations in the fleet (D20, 4.15, [[EXP-20261222-sxjjm0]]) | accepted; the namespace rule proposed | |
| rebelfleet 0003 | The home-only labs have their own `canary` group, ungated, moving with every tested `main` (D19, 4.8) | accepted | ADR-0031 in part |
