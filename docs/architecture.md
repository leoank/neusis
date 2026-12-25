# neusis: architecture

The design of the code for [[PRJ-0001]]. Decisions with their alternatives are recorded one
per file in `decisions/`; this document says how the pieces fit and links them. The
decisions that predate the notebook were backfilled as ADR-0002 to ADR-0014; the
day-by-day history before 2026-11-03 is `history/porting.md`.

## Goals and constraints
- Configure every machine of the fleet (macOS laptops, lab Linux builders, OCI cloud
  hosts) and every user's home from one flake, on NixOS, nix-darwin and standalone
  home-manager.
- Be a library as well as a fleet: consumer repos import `flakeModules.default` and the
  exported `nixosModules` / `darwinModules` / `homeModules` without inheriting our machines.
- No surprises: every feature is opt-in per user or per machine; shared defaults never
  turn something on.
- Never hardcode a system; the machines declared in the labs drive which systems are built.
- Secrets never exist in plaintext in the repo (agenix-rekey).
- Every change is checkable before a switch: the T0–T4 ladder in `testing.md`.

## Data model
Everything a flake declares is under `flake.neusis`, typed in `modules/core/schema.nix`.

- **Labs** (`labs.<lab>`, `fleet/labs/<lab>/`, ADR-0039): a lab owns its machines, deploy
  groups, tailnets, signers, repository, secrets and access. Its machines carry what is
  theirs: system, host key, deploy group, and a `builder` entry if they build for others.
  A machine with `manage = "homes"` is one whose system is not ours (the LMB sparks, without
  root; the lab's servers, whose systems the lab manages), where only users' standalone
  homes are built (ADR-0028).
- **Users** (`users.<user>`, `fleet/users/<user>/`): name, shell, keys, home bundles, and
  `homes.<machine>`, the modules their home has there.
- **Access** (`labs.<lab>.access`, ADR-0042): roles, bindings, permits and forbids in
  Cedar's terms, resolved in Nix to the accounts of each machine and checked against `cedar`.
- **Machines** (`fleet/labs/anklab/machines/<host>.nix`): one file per host, which enables
  modules and sets data; `_`-prefixed files are shared snippets.
- **Modules** (`modules/<capability>/`, ADR-0040, ADR-0047): a capability has one directory,
  one namespace `neusis.<capability>` and one export name. The builders import every one
  into every machine and home (ADR-0041), and it changes nothing until enabled. What it can
  read from the lab (`config.neusis.{lab,host}`) are its option defaults (ADR-0045).
  A flake lists the modules it keeps for itself in `flake.neusis.modules`.
- **Secrets** (`fleet/secrets/`): `.age` sources per user and common, rekeyed per host
  under `rekeyed/<host>/`.
- **Derived and rebuildable**: `flake.nix` (flake-file), `flake.lock`, the rekeyed
  secrets, the encrypted terraform state under `infra/<stack>/`, the docs site.

## Components

```mermaid
flowchart LR
  users[users + bundles] --> lib
  labs[labs: machines, access, groups] --> lib[lib: queries, module lists, evaluators]
  mods[modules, by capability] --> lib
  lib --> cfg[nixos / darwin / home configurations]
  cfg --> checks[tests: nix-unit, flake checks, VM tests]
  cfg --> ci[CI gates + update pipelines]
  ci --> deploy[deploy/canary, deploy/stable branches]
  deploy --> comin[comin on each host]
  infra[terranix stacks] --> oci[OCI + Cloudflare]
  cli[neusis CLI] --> oci
  cli --> cfg
```

- `modules/core/`: the lib in three layers (ADR-0043). `_labs.nix` and `_access.nix` answer
  questions about the declared data, `_modules.nix` gives the module list of a machine or a
  home, `_build.nix` evaluates them and makes the flake's configurations and checks.
  `_doctor.nix` is what is wrong with the data, `flake.neusis.doctor`: its errors stop the
  configurations from being built, and `neusis repo doctor` shows the warnings too.
- `modules/testing/`: the test harness (ADR-0051) and `fleet-diff`, which proves by
  derivation that a refactor changed nothing (ADR-0046). Tests sit beside what they test.
- `flakeModules.{default,testing,agenix,terranix}`: what a consumer imports. Each takes the
  neusis flake as an argument, so a consumer brings only nixpkgs, home-manager and
  nix-darwin (ADR-0048). `examples/minimal` and `examples/lab-server` are two, evaluated and
  tested by CI.
- A shared server is made of capabilities of its own (ADR-0050): `server` (the base), `disk-layout`,
  `zfs`, `shared-data`, `static-network`, `nfs`, `nvidia`, `containers`, `libvirt`, `ollama`,
  `ipmi`, `server-desktop`, `install-image`, and in `metrics` the exporters and the journal that a
  hub collects. What a user may do with them is a permission in the lab's `access` (`data`,
  `containers`, `virt`, `ipmi`). None of them makes a user root who is not an administrator:
  `containers` is without root, and `virt` and `ipmi`, which are as good as root, go only with
  `sudo`.
- `fleet/`: ank's fleet, a second import root that will be a repository of its own
  (ADR-0038). The library builds and passes its tests without it, which CI checks.
- `.github/workflows/`: `tests.yml` and `gates.yml` build and test, `update-inputs.yml`
  bumps inputs, `move-pins.yml` moves the ones pinned to a release or tag, `pipeline.yml` / `promote.yml` move commits to the `deploy/*` branches
  that comin on each enrolled host follows (`auto-update-spec.md`).
  `kalam-zero-release.yml` republishes kalam-zero's `init.lua` on the rolling
  `kalam-zero` release after its headless test passes (ADR-0016).
- `fleet/infra/` + `modules/cloud/terranix/`: OpenTofu stacks for the OCI base image,
  the hosts, and Cloudflare tunnels (`cloud/tutorial.md`).
- `cli/`: the Go `neusis` CLI (ADR-0049): the core (`core/`: the repo group, and `neusis <name>` as the
  executable `neusis-<name>` on PATH) and the extensions `machine/` and `builders/`.
- Packages live with their capability: kalam (nixvim flavours, including kalam-zero for
  machines without Nix), gclb, `neusis-notify`, `neusis-ci-mail`, `neusis-update`; the CLI's core and `neusis-machine` are in `cli/`.

## Stack
- Nix flakes with flake-parts, the dendritic pattern via import-tree, and flake-file for
  the generated `flake.nix` (ADR-0002), under a typed `flake.neusis.*` schema (ADR-0003, ADR-0039).
- Modules that run on both platforms pick their parts by `_class` (ADR-0044), and
  everything is opt-in (ADR-0005).
- nixpkgs, nix-darwin and home-manager on the current stable release (26.11), moved to the
  next one by the bot (ADR-0037), plus `pkgs.unstable`.
- agenix-rekey for secrets (ADR-0006); nix-unit and NixOS VM tests (ADR-0007);
  Tailscale with profiles (ADR-0008).
- terranix + OpenTofu for cloud infrastructure (ADR-0010), one base image plus bootstrap
  (ADR-0011).
- comin pull deploys from signed `deploy/*` branches (ADR-0012), driven by a GitHub App
  (ADR-0013), with an attic cache on spirit (ADR-0014; the client module and how it pushes,
  ADR-0035; the lab machines share through harmonia and the secrets come from a script,
  ADR-0036; all of it in [cache.md](cache.md)). The spark homes, which have no root
  for comin, follow `deploy/canary` the same way from a cron tick (ADR-0030); the lab
  servers' homes from a systemd user timer, also their `testing-<host>` branch, through the
  same step, `neusis update follow` (ADR-0031). A fleet in a private repository gives them all
  one read-only deploy key (ADR-0053).
- A fleet's CI can run on its own machines, other people's among them: `neusis.runner` runs GitHub's
  runner as a service of an account (ADR-0054).
- darwin programs that hold a privacy grant run from copies signed with self-signed keys
  kept in agenix (ADR-0022), registered in `neusis.signing.programs` and signed by one
  launchd job per scope, the system's and a home's (ADR-0033).
- Remote builders come from the lab's machines with a `builder` entry into a runtime file each machine can edit
  with `neusis builders` (ADR-0034).
- Go for the CLI.

## Phases
The project page's *Progress* checklist tracks the milestones; the specs that plan the
larger ones are `auto-update-spec.md` and `history/cloud-terranix-spec.md`.

## Open questions
See *Open questions* on [[PRJ-0001]].
