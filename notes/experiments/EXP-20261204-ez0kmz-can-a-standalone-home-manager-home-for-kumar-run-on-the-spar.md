---
id: EXP-20261204-ez0kmz
type: experiment
schema_version: 1
title: Can a standalone home-manager home for kumar run on the sparks from the launcher, with every file under the host's XDG directories, one generation per spark, and direnv layouts kept off NFS?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261204-evhv4d]
created: 2026-12-04
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
[[EXP-20261204-evhv4d]] gives a spark login zsh inside the proot Nix environment, with each
host's own XDG directories. Phase items H3, H4, H5 and H6 build on it: a home-manager home that
writes nothing at the top of the shared NFS home, its state per spark, and direnv that never
leaves one host's store paths in a project folder on NFS. Before any of it goes into neusis, a
lab flake tests it. It pins neusis' nixpkgs and home-manager (release-26.05), with one home per
spark: zsh, git, direnv with nix-direnv, hello and ripgrep. A `shared-home` module points
`xdg.*Home` at `~/<root>/hosts/<host>/…` (cache on `/ssd`), sets `nix.assumeXdg`, turns off the
`~/.zshenv` home-manager writes for a moved `dotDir`, and asserts that every `home.file` target
lies under the host's directory.

## Hypothesis and predictions
- H1 (H3 of the phase) The assertion holds for the lab home, and fires when `~/.zshenv` is
  left on: home-manager's zsh module writes it whenever `dotDir` is not the home directory.
- H2 (H6) The activation package builds on lgspark4 inside the launcher, mostly from caches.
  Activation succeeds, the profile lands in the host's XDG state, and the next login runs
  home-manager's zsh with its `.zshrc` and `hm-session-vars`. Only `~/<root>` changes; nothing
  appears in `~/.config`, `~/.local` or `~/.cache`.
- H3 (H4) The same activation on lgspark5 gives lgspark5 its own generation and leaves
  lgspark4's untouched. Re-activating an unchanged generation takes seconds, so a switch loop
  over the sparks is cheap.
- H4 (H5) With a per-host `direnv_layout_dir` on `/ssd`, `use flake` in a project on NFS loads
  the dev shell, and no `.direnv/` appears in the project.
- H5 (the real-login gap of the previous experiment) A login bash through ssh, with a copy of
  the real `~/.profile` and `~/.bashrc` plus the stub line under a scratch `HOME`, ends in the
  launcher's zsh: the chain is `~/.profile` → `lmbwide.profile` → `~/.bashrc` →
  `lmbwide.bashrc` → stub.

## Plan
1. `notes/runs/RUN-20261204-ez1gfg/run.sh` from rogue:
   - evaluate the lab homes and the assertion on rogue;
   - set up `~/.neusis-exp` with launcher v2, which prefers home-manager's zsh and adds the
     legacy `nix-*` commands home-manager's activation calls;
   - build and activate on lgspark4, then log in through the pty;
   - activate on lgspark5, and again on lgspark4, timing both;
   - try direnv in a project folder;
   - the login chain under a scratch `HOME`;
   - list what changed in `~` outside the test root, then remove it.

## Success criteria
H1-H4 must hold before a neusis `ank@lgspark*` home is written (phase H6). H5 must hold before
the stub line goes into the real `~/.bashrc`, which stays Ank's call.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261204-ez1gfg]] the lab home on lgspark4 and lgspark5: assertion, build, activation, login, switch loop, direnv, the real login chain; attempt 4 ran clean after three fixed failures (network drop, remote quoting, home-manager's `nix-env` lookup); H1-H5 held, with one leak: the `/ssd` cache home's `.keep` linked under `~/ssd`

## Conclusion
*Draft by agent:claude, awaiting review.* A stock home-manager home runs per spark from the
launcher, with every file under the host's directories, apart from one leak with a known fix.
- **H1 held.** Both spark homes evaluate. The `leaky` variant fails with `shared home: files
  outside ~/.neusis-exp/hosts/lgspark4: .zshenv`.
- **H2 held except for one file.**
  - Activation succeeds (rc 0). The profile lands in `hosts/lgspark4/state/nix/profile`.
  - The next login is home-manager's zsh (prompt `lgspark4(hm)%`, `hm-session-vars` sourced),
    with hello, rg and direnv from the profile.
  - The generation built in 289 s the first time (attempt 3), and in 1 s once it was in the
    store.
  - The exception: home-manager linked `~/ssd/kumar/proot-exp/store-termux/cache/.keep`. Its
    `xdg.nix` always declares `${cacheHome}/.keep`. A target outside `homeDirectory` keeps its
    absolute path, and the linker puts it under `$HOME` anyway. The assertion missed it because
    it exempted the cache-home prefix; it should not.
  - Two fixes for the neusis module: keep every `xdg.*Home` under the host's directory in
    `~`, or keep the cache on `/ssd`, disable that one `home.file` entry, and drop the
    exemption.
- **H3 held.** lgspark5 got its own generation and profile, and lgspark4's stayed as it was.
  Re-activating an unchanged generation took 0-1 s, so a switch loop over the sparks is cheap.
- **H4 held.** `use flake` in a project on NFS gave cowsay in 7 s the first time and 0 s
  after. No `.direnv/` appeared in the project; the one layout lives in the cache on `/ssd`.
- **H5 held.** A login bash running copies of the real `~/.profile` and `~/.bashrc`, plus the
  stub line, under a scratch `HOME`, ended in the launcher's zsh with home-manager's prompt.
- **A requirement for the neusis module:** home-manager's `activate` finds the legacy
  commands only beside the resolved `nix-env` (`dirname(readlink -m $(type -p nix-env))`). The
  launcher therefore needs a directory with a real file (a hard link to the static nix) and
  `nix-env`, `nix-build` and `nix-store` as symlinks to it, not symlinks into
  `proot-exp/bin`.

The success criteria for H6 are met, so a neusis `ank@lgspark*` home can be written, with the
cache-home leak fixed and the assertion tightened. H5 holding means the stub line works through
the real login chain. Adding it to the real `~/.bashrc` stays Ank's call.
[[EXP-20261204-fb3e1p]] compares this XDG redirect with a stock home behind proot binds.
