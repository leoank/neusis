---
id: EXP-20261207-h8n9nd
type: experiment
schema_version: 1
title: "Under the swapped HOME on a spark: where a new top-level directory lands, whether the cache push works with the signing key bound back, which real dotfiles need binding back, and what the launcher costs at login"
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261204-fb3e1p]
created: 2026-12-07
author: agent:claude
review: pending
protocols: []
materials: []
tags: []
---

## Question
ADR-0028 (Ank, 2026-12-07) runs each spark's home behind a swapped `$HOME` in proot, chosen on
[[EXP-20261204-fb3e1p]]. That experiment left four points open, and they shape the launcher
module H6 builds:
- where a new top-level directory made inside the swap lands;
- whether a spark can still push to the signed cache when only `~/.config/nix` is bound back
  (the key stays a plain file in the shared home, so jobs keep pushing);
- which of the real home's dot entries the launcher must bind back;
- what the launcher and home-manager's zsh cost at each login.

## Hypothesis and predictions
- H1 `mkdir ~/swaptest-new` inside the swap lands in the spark's home
  (`hosts/lgspark4/home/swaptest-new`), not in the real one. It is absent on lgspark4 outside
  proot and on hex, and still there at the next login on that spark. A directory made inside a
  bound-back entry (the test root) is visible everywhere.
- H2 With `~/.config/nix` bound back, `nix copy` from inside the swap into a test file cache on
  `/flash`, signed with `lmb-cache-1.sec`, succeeds. The narinfo carries an `lmb-cache-1`
  signature, and hex sees the cache.
- H3 The real home's dot entries (seen 2026-12-07: login files for bash and csh,
  `.bash_history`, `.lesshst`, `.nv`, `.quota`, `.ssh`, `.cache`, `.local`, and `.config` with
  `matplotlib` and `nix`) need no binds back beyond `~/.ssh` and `~/.config/nix`.
- H4 Ten interactive starts through the launcher into home-manager's zsh cost well under 1 s
  each more than plain bash.

## Plan
1. `notes/runs/RUN-20261207-h8qfpc/run.sh` from rogue, on lgspark4 under `~/.neusis-exp3`.
   It uses launcher v4: the swap with `~/.ssh`, `~/.config/nix` and the real home's non-dot
   entries bound back. It reuses fb3e1p's lab home without the secret.
   - Build and activate the home.
   - Make a top-level directory and one inside the bound test root, then look from outside
     proot, from hex and at the next login.
   - Push `hello`'s closure to `/net/flash/flash/kumar/nix-cache-exp`, check the signature,
     and remove the test cache.
   - List the real home's dot entries (names only).
   - Time ten starts each: plain bash, and the launcher.
   - Find what changed in the real home, then remove the test root.

## Success criteria
- H2 and H3 must hold, and H4 must stay under 1 s per login, for the launcher module to be
  written as ADR-0028 says.
- If H1 holds, the module (or a login message) must say that new top-level directories stay on
  the spark. If it fails, the swap leaks and ADR-0028 needs revisiting.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261207-h8qfpc]] the swap on lgspark4: new top-level dir, signed push with the key bound back, dot-entry inventory, login cost; H1-H4 held (H4 from followup.sh, 0.17 s per start), nothing written to the real home

## Conclusion
*Draft by agent:claude, awaiting review.* The swap behaves as ADR-0028 assumes. The launcher
module can be written as it says.
- **H1 held.**
  - `~/swaptest-new` made inside the swap landed in `hosts/lgspark4/home/`. It was absent from
    the real home, both on lgspark4 outside proot and on hex, and still there at the next login.
  - A directory made inside a bound-back entry was visible everywhere.
  - So new top-level directories are per spark, by design. Shared work goes inside an
    existing real directory, and the launcher's login message (or the guide) should say so.
- **H2 held.** With `~/.config/nix` bound back, the key was readable inside. `nix copy` of
  hello's closure (5 paths) into a test cache on `/flash` succeeded, hello's narinfo carries an
  `lmb-cache-1` signature, and hex saw all 5 narinfos.
- **H3 held.** The real home's dot entries are only the bash and csh login files,
  `.bash_history`, `.lesshst`, `.nv`, `.quota`, `.ssh`, `.cache`, `.local` (an old
  `state/nix`) and `.config` (`matplotlib`, `nix`). Of these, `.ssh` and `.config/nix` are
  the binds back the home needs. Inside the swap, `~` held only the spark's own files, `snap`
  and those two.
- **H4 held.** A start through the launcher into home-manager's zsh took 0.17 s (mean of 10).
  Plain bash took 0.001 s, and bash with the real `~/.bashrc` 0.011 s. An `ls` of a bound-back
  directory added nothing measurable.

Nothing was written to the real home.
