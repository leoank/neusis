---
id: PHS-20261202-jt9nf7
type: phase
schema_version: 1
title: Nix on lgspark1 without root
project: PRJ-0001
status: active
since: 80f008c1bef22f6b16c4506f220c1b0cacfd542e    # the branch's base: the phase began with the branch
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
- [ ] S7 The sparks as build machines. Done: builds under proot-termux cost 2.3x on configure-heavy work, 1.4x on compiling ([[EXP-20261202-paxkzz]]); sharing works both through a signed file cache on Ceph and by `nix copy` over ssh into another spark's proot store ([[EXP-20261202-paxk6w]]); Ank chose the Ceph cache (ADR-0025, proposed), recipe and its limits from [[EXP-20261202-rabxdn]]. Remaining: S7a-S7d below
- [x] S6 Several sparks ([[EXP-20261202-p70j2j]]: proot-termux passes everywhere, same paths on lgspark1/4/5): the same flake gives the same paths on lgspark2 and substitutes there; never one store on NFS shared by two hosts (SQLite WAL; `use-sqlite-wal = false` at the least)
- [x] S8 Nix-based projects in SLURM jobs on the lab's cluster (x86_64 nodes; submit from hex, hal, max) ([[EXP-20261202-pfp5z8]]: nix-user-chroot in a job, sandbox on; GPU jobs [[EXP-20261202-psew1a]]: PyTorch at 12.5 TFLOP/s on an RTX 2080 Ti)

Open work, handed over 2026-12-02 (read `docs/lmb/compute.md` first; it has every recipe these
items refer to. Everything runs as kumar from rogue, through the ssh aliases; scripts go in a
yajna run before anything is probed):
- [ ] S7a Prune script for the Ceph cache `/cephfs/kumar/nix-cache` (empty since 2026-12-02, key `lmb-cache-1` in `~/.config/nix/` on the shared home). Nix has no GC for file caches. [[EXP-20261202-rabxdn]] H3 showed why it must work on whole closures: deleting one narinfo makes every cached path that refers to it get rebuilt by consumers (and the dry run wrongly promises a fetch; `nix store verify --all` does not notice). Rule to implement and test as a new experiment: pick narinfos by age; also delete every narinfo whose `References:` names a deleted one, repeat until stable; then remove NARs that no narinfo's `URL:` names and that are older than a day (a push writes the NAR before its narinfo). Test: after pruning, a consumer's fetch of each remaining path builds nothing. Run it from a spark (proot not needed: it only edits files) or a SLURM job; then decide with Ank whether a cron-like job is possible (no root, no user systemd known on the sparks)
- [ ] S7b Put the cache into the guide's templates and wrappers: the spark snippet (`p()` in "Nix on a spark") and the sbatch template in `docs/lmb/compute.md` should list `file:///cephfs/kumar/nix-cache` before cache.nixos.org and trust `lmb-cache-1` (`cat ~/.config/nix/lmb-cache-1.pub`), and show a push of the job's result (whole closure, `nix copy --to "file://…?compression=zstd&secret-key=…"`). Verify with one spark and one SLURM job (a fresh job should fetch a pushed dev shell from Ceph). Ceph quota for kumar is unknown: check (`df`/`getfattr -n ceph.quota.max_bytes /cephfs/kumar`) before pushing CUDA closures (several GB each)
- [ ] S7c rogue offloads aarch64-linux builds to a spark: an ssh store whose remote program is nix inside proot works for `nix copy` ([[EXP-20261202-paxk6w]]: wrapper `proot -b <store>:/nix nix daemon --stdio --force-trusted`, needs `daemon-trust-override`, paths must be signed). Untested as a *builder* (`builders = ssh-ng://lgspark4?remote-program=… aarch64-linux`), in particular without a sandbox on the spark and with rogue's nix-daemon (root) needing ssh access to kumar's account. The builder entry belongs in neusis' builders registry (`modules/registry/builders/`), opt-in for rogue; experiment first. Note the sparks' builds are not bit-identical to Hydra's (no sandbox)
- [ ] S7d Questions for Ank: (1) the signing key's secret half sits on the NFS home (0600), so root on any client could read it; acceptable, or move it (sparks' `/ssd` only, with jobs not signing)? (2) once attic on spirit (ADR-0014) is live, feed it from the Ceph cache? The lab machines cannot reach the tailnet, so a spark would have to push outwards, or rogue relay
- [ ] D1 Draft conclusions waiting for Ank's approval (agent drafts, `review: pending`): [[EXP-20261202-jvnbcp]], [[EXP-20261202-jvnbjz]], [[EXP-20261202-p70j2j]], [[EXP-20261202-pfp5z8]], [[EXP-20261202-psew1a]], [[EXP-20261202-paxkzz]], [[EXP-20261202-paxk6w]], [[EXP-20261202-rabxdn]]; and ADR-0025 (proposed). The branch review [[REV-20261202-jv6te8]] has no threads; a human approves it
- [ ] D2 TMPDIR experiment [[EXP-20261202-kw4ca5]] (why home-manager agenix secrets vanish on rogue: macOS' dirhelper cleans `$TMPDIR` daily at 03:35 of files unread for 3 days): canaries were planted 2026-12-02 18:11; after 03:35 on 2026-12-03 run `notes/runs/RUN-20261202-kw4dfs/run.sh check` on rogue, record it in that run, conclude the experiment. If confirmed: (a) a fix in neusis, moving darwin home-manager agenix's `secretsDir`/`secretsMountPoint` out of `$TMPDIR` (with its test under `modules/tests/`), and (b) Ank reports it upstream to agenix (he wants to report it himself once confirmed; similar issues were searched during the experiment, see its page)
- [ ] D3 Ceph mount ([[EXP-20261202-mvs0hr]], module `modules/agnosticModules/smb-mount.nix`): after Ank's `darwin-rebuild switch` on rogue, check `/Volumes/lmb/cephfs` links to the mounted share and survives a reboot, then run H3 (the tailnet drops: the launchd agent must notice the stale mount through its `timeout 15 ls` and remount). Do not retry a failing password: LMB accounts lock out
- [ ] D4 curiosity's Ceph mount at `/mnt/lmb/cephfs` is written but **not committed** (it was left uncommitted in the lgspark-nix worktree; evaluation fails until the secret is rekeyed). To redo it: in `modules/machines/curiosity.nix` import `self.nixosModules.smb-mount`, add `age.secrets.lmbPassword.rekeyFile = ../secrets/ank/mailMrclmb.age`, and declare `neusis.services.smb-mount.mounts.lmb-cephfs` as rogue's (`modules/machines/rogue.nix`: same server, share, path, user, owner) with `passwordFile = config.age.secrets.lmbPassword.path` and `mountPoint = "/mnt/lmb/cephfs"`. Ank runs `agenix rekey`; commit the rekeyed file with it; T1 then evaluates curiosity. Earlier, `mount.cifs` had to be called directly on curiosity (a missing helper); the module's fileSystems entry relies on cifs-utils in the system, check it mounts
- [ ] D5 `/flash` ([[EXP-20261202-mnrzmy]]): the fast SSD NFS export exists (reached under `/net/<server>/flash`) but has no directory for kumar; Ank asked the admin. When it exists, rerun `notes/runs/RUN-20261202-mns01z/run.sh` and decide whether job data or spark stores belong there (never a shared store, ADR-0025)
- [ ] D6 Small fixes: `notes/runs/RUN-20261202-paxmsn/remote.sh` calls `deviceQuery` by name; cuda-samples 13 keeps it at `<out>/1_Utilities/deviceQuery/deviceQuery` (fixed in the cluster's `gpu-job.sh` already). Downloads from cache.nixos-cuda.org on lgspark4 were erratic (2.5 GiB in 2 h, then 5.8 GiB in 3 min): worth one timed retest before blaming the network
- [ ] D7 Tailnet: bbaum-pc-5 still advertises three whole /24s next to the /32s (written before the per-host policy); Ank prefers exact hosts only. Which hosts behind them are used is unknown: ask Ank before removing them (`ts-routes.ps1 -Remove`, then `neusis-ts-routes runxi bbaum-pc-5 --apply`). lgspark2 has been down since November; add it when it answers

Shared NFS home (after the store; not started. The same home is mounted on the aarch64 sparks and the x86_64 hex, hal, max and cluster nodes, so every item must leave the x86_64 machines untouched; test on lgspark4/5 and hex):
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
