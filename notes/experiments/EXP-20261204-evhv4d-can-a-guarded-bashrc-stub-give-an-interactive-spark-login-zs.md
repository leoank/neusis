---
id: EXP-20261204-evhv4d
type: experiment
schema_version: 1
title: Can a guarded ~/.bashrc stub give an interactive spark login zsh inside the proot Nix env with per-host XDG directories, while leaving non-interactive shells and the x86_64 hosts untouched?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-jvnbjz, EXP-20261202-p70j2j, EXP-20261203-07bzhm]
created: 2026-12-04
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
The home folder is one NFS home on every LMB machine: the aarch64 sparks, and the x86_64 hex,
hal, max and cluster nodes. Nix on a spark runs inside proot-termux, which shows the spark's
`/ssd` store as `/nix` (`docs/lmb/compute.md`); a `/nix/store` path means nothing outside it,
or on another host. Phase items H1, H2 and H5 ask how a login on a spark can get a Nix shell
(zsh, later a home-manager profile) without breaking anything else. The design to test:
- one line in the shared `~/.bashrc` sources a stub;
- on a spark, for interactive shells only, the stub `exec`s a launcher that starts zsh from
  the spark's store inside proot;
- per-host XDG directories (`~/.neusis/hosts/<host>/{config,data,state}`, cache on `/ssd`) and
  nix's `use-xdg-base-directories`, so profiles and state never cross hosts.
Everything is tested under a separate root (`~/.neusis-exp`, through `bash --rcfile`), so the
real `~/.bashrc` is never changed.

## Hypothesis and predictions
- H1 On lgspark4 and lgspark5, an interactive shell started with the stub becomes zsh 5.9
  inside proot: `/nix/store` is visible, `NEUSIS_ENV` names the host, and the XDG variables
  point at that host's directories.
- H2 Inside it, `nix profile install` puts the profile under the host's `XDG_STATE_HOME`, not
  `~/.nix-profile` or `~/.local/state`. Each spark gets its own. The top level of `~` gains
  nothing but the test root.
- H3 The stub changes nothing elsewhere:
  - a non-interactive bash on a spark (what ssh commands, scp, rsync and our scripts run)
    returns from the stub and goes on;
  - an interactive bash on hex stays bash;
  - the stub costs well under 50 ms there.
- H4 It fails safe. A `disable` file in the host directory gives plain bash. So does a missing
  zsh in the store, with one warning line, never a dead login.

## Plan
1. `notes/runs/RUN-20261204-evm1cm/run.sh` from rogue:
   - inventory, read-only: the dotfiles at the top of `~` (names only), the lines of
     `~/.bashrc`, `~/.bash_profile` and `~/.profile` that source, return or exec; the login
     shell; a snapshot of `ls -A ~`;
   - set up `~/.neusis-exp` (the stub, the launcher, a lab flake pinned to neusis' nixpkgs)
     and build zsh and hello into each spark's store;
   - drive interactive shells through `ssh -tt` with commands on stdin;
   - check the non-interactive, hex, disable and broken-store cases;
   - compare `ls -A ~` again, then remove `~/.neusis-exp`.
2. If it holds, the stub and launcher go into neusis (H6) and the real `~/.bashrc` gets its
   line only on Ank's word.

## Success criteria
H1-H4 hold on both sparks and on hex. Any failure of H3 or H4 stops the design: the shared
`~/.bashrc` must never break a machine.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261204-evm1cm]] the stub under `~/.neusis-exp` on lgspark4, lgspark5 and hex: interactive, non-interactive, disabled and broken cases: H1-H4 hold; the stub costs about 3 ms on hex

## Conclusion
Draft (agent), awaiting review.

The design works:
- **Sparks:** on both sparks the stub turned an interactive bash into zsh inside proot, with
  each host's own XDG directories and Nix profile, and the top of `~` stayed as it was.
- **Elsewhere:** non-interactive shells and hex were untouched; the stub adds about 3 ms to an
  interactive bash start there.
- **Failure:** a disabled host or a missing zsh falls back to bash with one line of warning.

Two things are left for the real install:
- **A real login.** The test entered through `bash --rcfile`, not sshd → login bash →
  `~/.profile` → `~/.bashrc`, where the stub line would come after `lmbwide.bashrc`.
- **proot failing after the `exec`.** The fallback catches missing pieces, not a proot crash.
  So the first real install should keep a way in that skips the stub, e.g.
  `ssh -t lgspark4 bash --norc`.

Also found: `~/.nix-profile` in the shared home is a dangling link from 2026-10-19 into an
empty `~/.local/state/nix/profiles/`. Any Nix with default settings on any LMB host would
start a profile there; removing both is Ank's call.

Next: home-manager on top of this launcher (H3, H4, H6), and direnv's per-host layout (H5).
