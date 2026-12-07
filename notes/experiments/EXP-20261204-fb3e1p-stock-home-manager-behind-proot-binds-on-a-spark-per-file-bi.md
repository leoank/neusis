---
id: EXP-20261204-fb3e1p
type: experiment
schema_version: 1
title: "Stock home-manager behind proot binds on a spark: per-file binds or a swapped HOME, against the XDG redirect, and agenix home secrets with a per-spark key"
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261204-evhv4d, EXP-20261204-ez0kmz]
created: 2026-12-04
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
[[EXP-20261204-ez0kmz]] keeps home-manager inside the shared NFS home by redirecting its XDG
directories and asserting that no file lands elsewhere. Ank's alternative (2026-12-04): since
everything on a spark runs inside proot anyway, give each spark its own view of the home through
proot binds, and run home-manager unchanged. Then neusis' existing home bundles, written for an
ordinary home, need no per-module fixes. Two layouts:
- **A, per-file binds:** `~/.config`, `~/.local`, `~/.cache` and each top-level file the
  generation writes (plus `~/.nix-profile`) are bound to the spark's directory.
- **B, swapped home:** `$HOME` is bound to the spark's own home, with the real home's
  non-dot entries and `~/.ssh` bound back in.

Shared secrets come through agenix in the home (Ank, 2026-12-04). The sparks' host keys are
root-only, so each spark gets its own user key on its local disk. This tests it with a
throwaway key and a dummy secret.

## Hypothesis and predictions
- H1 Layout B: a stock home-manager home (zsh with the default `dotDir`, git, direnv with
  nix-direnv, hello, an agenix secret) activates with `$gen/activate` inside proot. A login
  gets home-manager's zsh. The real home, as seen outside proot and on hex, gains nothing (no
  `~/.zshrc`, `~/.zshenv`, `~/.nix-profile`), while `~/.ssh` and the non-dot entries stay
  visible inside.
- H2 Layout A: the same, if proot binds a path the real home lacks and lets home-manager
  replace it with a link. If proot refuses either, A fails at activation and B is the layout.
- H3 agenix: a dummy secret, encrypted on rogue to an ed25519 key made on lgspark4
  (`/ssd/kumar/.neusis-exp-key`, mode 0600 in a 0700 directory), is decrypted at login by the
  launcher, which runs the mount script home-manager's systemd unit names (there is no systemd
  inside proot). It lands in `/run/user/<uid>/agenix` with the right contents (compared by
  hash) and is gone from the real home's view.
- H4 direnv with a per-host layout dir works in a project on NFS as in [[EXP-20261204-ez0kmz]].

## Plan
1. `notes/runs/RUN-20261204-fbaavw/run.sh` from rogue:
   - make the key on lgspark4 and encrypt the dummy secret on rogue to its public half;
   - build the lab home (pinned neusis inputs) on lgspark4;
   - for layout B, then A: activate, log in through the pty, run the checks, and list what
     changed in the real home;
   - remove the test root, the key and the per-spark homes.
2. Compare with the XDG redirect: what each needs from a neusis home bundle, and what it costs
   at login.

## Success criteria
- One bind layout passes H1 or H2, H3 and H4 with nothing leaking into the real home. Then H6
  is built on it: neusis' home plus a proot launcher module, with keys per spark in the
  registry.
- Otherwise the XDG redirect stays.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261204-fbaavw]] layouts B and A with a stock home-manager home and an agenix dummy secret on lgspark4; attempt 2: B passed everything with nothing in the real home, A leaked six files into it, the per-spark key decrypted the secret in both; attempt 1 found that activation inside proot reaches the real user systemd

## Conclusion
*Draft by agent:claude, awaiting review.* Layout B, the swapped home, works with a stock
home-manager home. Layout A leaks. A per-spark user key decrypts agenix secrets.
- **H1 held (B).**
  - Activation succeeds (rc 0), and a login gets home-manager's zsh from `~/.nix-profile`, with
    its `~/.zshrc` link.
  - Inside, `~/.ssh` (3 entries) and `snap` are visible. The real `~/.config/nix` is hidden, so
    the launcher must read the cache's public key before entering proot, as it does now.
  - Nothing is added to the real home, on lgspark4 or on hex.
  - The home needed one change: `home.activation.reloadSystemd` as a no-op. Without it,
    activation inside proot reaches the spark's real user systemd over the session bus (attempt
    1). That applies to the XDG redirect as well.
- **H2 failed (A).** It is rejected for two reasons.
  - proot skips a bind whose source does not exist. Before the first activation,
    `hosts/<host>/home/.zshrc` and the other top-level files did not exist, so home-manager
    linked `~/.zshrc`, `~/.zshenv` and `~/.nix-profile` into the real home.
  - Files that no module declares are written straight to the real home as well:
    `~/.zsh_history`, `~/.zcompdump` and `~/.nix-defexpr`. No list of names in advance can
    cover them.
- **H3 held.** An ed25519 key made on lgspark4 (0600 in a 0700 directory on `/ssd`) decrypted
  the dummy secret. The launcher ran the agenix unit's `ExecStart` at login, and the secret
  appeared at `/run/user/<uid>/agenix.d/1`, with the hash it was encrypted from, in both layouts.
  The sparks' host keys are root-only, so per-spark user keys are the way.
- **H4 held.** direnv loaded the project's dev shell in both layouts, with no `.direnv/` in
  the project.

**B against the XDG redirect ([[EXP-20261204-ez0kmz]]).** Both work.
- **What each needs from neusis:** B runs neusis' home bundles unchanged, apart from the
  `reloadSystemd` no-op. The redirect needs `dotDir`, the `.zshenv` switch-off, the assertion
  and a fix for the cache home's `.keep`.
- **Undeclared writes:** under B, files nothing declares (shell history, `.zcompdump`, anything
  a tool drops in `~`) land per spark. Under the redirect, a tool that ignores XDG writes to the
  shared home.
- **What B gives up:**
  - The real home's dot entries are not visible inside, except those bound back. `~/.ssh` is
    bound back now; any other shared dotfile needs its own bind.
  - Not tested: a new top-level directory made inside B (`mkdir ~/proj`) lands in the
    spark's home, not the real one, because only entries that already exist are bound back. It
    should be a follow-up before relying on B, or the launcher should steer work into
    existing real directories.
- **Recommendation for H6:** layout B. Write the neusis `ank@lgspark*` home as an ordinary
  home, plus a proot launcher module that does the following:
  - binds the spark's home and binds back the non-dot entries and `~/.ssh`;
  - provides the legacy nix commands as a hard link to the static nix, with symlinks to it;
  - mounts agenix at login;
  - reads the cache key before entering proot.

  Each spark gets a user key in the registry, and Ank runs `agenix rekey`.
