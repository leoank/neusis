---
id: PHS-20261202-jt9nf7
type: phase
schema_version: 1
title: Nix on lgspark1 without root
project: PRJ-0001
status: planned           # planned | active | done | abandoned
since: null               # the commit it started at: yajna phase start
until: null               # the commit it finished at: yajna phase done
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
tags: []
---

## Goal
Use Nix on lgspark1 (and the other DGX Sparks of the LMB cluster) without root and without
user namespaces, such that the binary caches are used, our flake projects build and enter
their dev shells unchanged, and home-manager works, all with a `$HOME` on NFS that every
machine of the cluster mounts. Every option is tried by experiment first; only then do we ask
Scientific Computing (Ivan) for something concrete, ranked by what the experiments showed.
Context: `REPORT.md` in `scratch/lgspark1-nix-report/` beside the worktrees, not in git (tests of 2026-10-30, status 2026-11-17)
and the no-root section of the Nix Installation Guide on the NixOS wiki.

The constraint everything rests on: a store path's hash covers the store directory, so the
caches serve only a store whose logical path is `/nix/store` (or exactly the one a cache was
built for). Without user namespaces `/nix/store` can appear only through a setuid helper,
ptrace, or the admin; otherwise we keep a store dir of our own and must fill its cache
ourselves. Deliberately out of scope: getting around the AppArmor restriction itself
(`aa-exec` into profiles that grant `userns`, and similar), which evades a site control.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.

Store (first):
- [x] S0 What the host offers without root: setuid Apptainer, AppArmor `userns` profiles, `/nix` state, a persistent local directory at the same path on every spark ([[EXP-20261202-jvnbcp]])
- [x] S1 proot with the store on local disk: current proot (5.5.0) against nixpkgs' 5.4.0 and the termux fork, with and without `PROOT_NO_SECCOMP`; does `test -x` work, does a Python dev shell import numpy, does a home-manager generation build, and how slow is it ([[EXP-20261202-jvnbjz]]: only the termux fork works; upstream 5.4.0/5.5.0 break `test -x`)
- [x] S1b proot-termux in daily use ([[EXP-20261202-paxkzz]]): a long build and a CUDA program under ptrace, the cost of heavy compilation, and the same on lgspark4/5 (2.3x on configure, 1.4x on compiling)
- [ ] S2 Apptainer, only if S0 finds a setuid install: a real `/nix/store` bound from local disk at native speed (dropped: none installed, [[EXP-20261202-jvnbcp]])
- [ ] S3 A store dir of our own with curiosity as its Hydra: dropped 2026-12-02 (Ank: curiosity is not to be the build machine; the sparks are). `hello` worked end to end before it stopped; the fixed-output seeding trick it found stays useful ([[EXP-20261202-k46pnt]])
- [ ] S4 Speculative, only if S1-S3 fail: a store dir of exactly ten characters (`/var/tmp/s`), filled from cache.nixos.org by rewriting each NAR byte for byte (`/nix/store/<h1>` to `/var/tmp/s/<h2>`, the same length)
- [x] S5 GPU ([[EXP-20261202-paxkzz]]): CUDA from nixpkgs finds the host's `libcuda` in the chosen environment (nix-gl-host, or a bind to `/run/opengl-driver/lib`): the bind works, PyTorch at 18.6 TFLOP/s on the GB10
- [ ] S7 The sparks as build machines (sharing: [[EXP-20261202-paxk6w]], both a signed Ceph cache and an ssh copy between sparks work; Ank chose the Ceph cache, ADR-0025, recipe from [[EXP-20261202-rabxdn]]): builds under proot-termux on a spark (S1b measures the cost), sharing results between sparks (`nix copy` over ssh, or one spark serving a cache), and rogue offloading aarch64-linux builds to a spark through an ssh store whose remote program is nix inside proot
- [x] S6 Several sparks ([[EXP-20261202-p70j2j]]: proot-termux passes everywhere, same paths on lgspark1/4/5): the same flake gives the same paths on lgspark2 and substitutes there; never one store on NFS shared by two hosts (SQLite WAL; `use-sqlite-wal = false` at the least)
- [ ] S8 Nix-based projects in SLURM jobs on the lab's cluster (x86_64 nodes; submit from hex, hal, max) ([[EXP-20261202-pfp5z8]])

Shared NFS home (after the store):
- [ ] H1 A hand-written `~/.bashrc` stub, never owned by home-manager, that enters the Nix environment only on an aarch64 spark and does nothing on every other machine of the cluster; `exec zsh` for interactive shells there instead of `chsh`
- [ ] H2 Per-host XDG directories (`~/.neusis/hosts/<host>/{config,data,state,cache}`) and `use-xdg-base-directories = true`, so the Nix profile, home-manager generations, GC roots and `~/.cache/nix` (report §4) never cross hosts or store layouts
- [ ] H3 home-manager writes only through `xdg.configFile` into those directories; a `shared-home` home module asserts no `home.file` lands in the top of `~`
- [ ] H4 Per-host state with a `switch on every spark` loop, against one state per class of spark that realises its profile on login; which is simpler and safe with each host's GC
- [ ] H5 direnv/nix-direnv: `direnv_layout_dir` per host, so `.direnv/` in NFS project folders never hands one host's store paths to another
- [ ] H6 neusis: a standalone home `ank@lgspark1` (`targets.genericLinux`, a small bundle), a static `nix` per architecture under `~/.neusis/bin/<arch>/`, and tests

Then:
- [ ] Ask Scientific Computing for the smallest change the experiments justify, in order of preference: users in `nix-users` with the daemon restarted (report §6); `/nix` owned by us on each spark (single-user install); an AppArmor profile that grants `userns` to nix-user-chroot only

## Notes
- The working guide for agents is `docs/lmb/compute.md`: what runs where, how to launch jobs, the traps. Keep it current as experiments conclude.
- Sparks (2026-12-02, checked from bbaum-pc-5): lgspark1, lgspark4 and lgspark5 answer;
  lgspark2 is down (no reply on the LAN either). Their addresses are in rogue's ssh config and
  bbaum-pc-5's routes, not here. rogue reaches them through bbaum-pc-5 (Windows, not managed
  by neusis), which advertises a /32 per spark next to its three /24s with
  `~\tailscale\ts-routes.ps1 -Add <host>` (only adds or removes, pings first). The runxi
  tailnet policy grants `tag:ank-neusis` exactly the routes bbaum-pc-5 advertises, listed
  between `// neusis-ts-routes bbaum-pc-5 begin/end` markers, with no autoApprovers: after
  `ts-routes.ps1 -Add`, `neusis-ts-routes runxi bbaum-pc-5 --apply` on rogue writes the list and
  enables the routes (2026-12-02; covering prefixes were tried the same day and dropped). lgspark4 and
  lgspark5 (reachable, no `/nix` at all, `/ssd` present) are the second and third hosts for
  S6 and the shared-home experiments.
