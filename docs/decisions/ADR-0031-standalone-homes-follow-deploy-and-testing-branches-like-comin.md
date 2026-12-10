# ADR-0031: Standalone homes follow a deploy branch and their testing branch like comin, through one shared step

Status: proposed (the choices are Ank's, 2026-12-10; this text awaits their review)
Date: 2026-12-10
Extends: ADR-0030 (the spark homes' cron tick); nothing in it is superseded.

## Context
ank's homes on the lab's servers (oppy, spirit, karkinos; `machines/cslab.nix`) are standalone
home-manager homes on NixOS systems the lab manages. They were switched by hand. Ank asked for
them to update themselves like the rest of the fleet, from `deploy/canary` and their testing
branches: it is only ank's home, not the lab's systems.

comin cannot do it. It runs as root and deploys `nixosConfigurations` or
`darwinConfigurations` only; home-manager support is an open feature request
(nlewo/comin#11, open since 2024-03). The sparks already have a comin-like updater for their
standalone homes, the cron tick of ADR-0030, but its update step lived inside the proot
launcher and knew no testing branch.

Alternatives considered:
- comin as the lab's system service: the systems are the lab's, and it would deploy them, not
  ank's home.
- A second, separate updater for the lab homes: two copies of the signature and state logic
  to keep in step.
- `deploy/stable` for the lab homes, as ghost001: safer for shared machines, but these homes
  are ank's alone, so Ank chose canary.

## Decision
- **One step, `neusis-follow`** (`homeModules/_home-follow`): `pick` prints the commit a home
  should switch to, and `done` records how the switch went. The commit is the deploy branch's
  new head, or the testing branch's when that is on top of the deploy branch (comin's rule),
  only if an allowed signer signed it (`git verify-commit` against `registry.signers.anklab`).
  It keeps comin-like state: a head is tried once, a failed one again after an hour, and one
  nobody trusted signed is not tried again. It fetches commits only (`--filter=tree:0`) into
  `<state>/follow.git`, and keeps `update.seen` as the sparks had it.
- **The sparks' tick** runs `neusis-follow` inside the swap and switches from outside as before.
  `autoUpdate.testingBranch` is new and null by default, so the sparks still follow canary only.
- **`homeModules.home-update`** is for homes with a systemd user manager. A user timer (every
  minute after the last check) runs a oneshot service. The service calls `neusis-follow`, then
  builds `homeConfigurations.<configName>` at the picked commit and activates it. Its unit is
  not restarted by its own activation (`X-RestartIfChanged = false`). With lingering
  (carpenter-shen-lab/neusis#10), it runs without a login.
- **The lab homes** follow `deploy/canary` and `testing-<host>`, built on each server: CI does
  not build them, as it does not build the sparks.

## Consequences
- The lab homes get each canary commit, or their testing branch, within a minute or two of it
  moving, with no hand switch.
- A commit that breaks only a lab home still promotes to canary, as with the sparks. That home's
  switch fails, it stays on its last generation, and the journal of `neusis-home-update` says so.
  Unlike comin there is no email.
- A testing branch that is not on top of the deploy branch is ignored, as comin ignores it, so
  a stale `testing-<host>` does not hold a home back.
- The sparks' update logic changed hands, not behaviour; their state carries over
  (`update.seen`), and `update.git` is no longer used.
- `checks.<system>.home-follow-cases` runs `neusis-follow` against a local repository with
  signed and unsigned commits.
