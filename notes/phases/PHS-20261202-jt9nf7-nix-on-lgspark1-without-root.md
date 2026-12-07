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
- [x] S2 Apptainer, only if S0 finds a setuid install: a real `/nix/store` bound from local disk at native speed (dropped: none installed, [[EXP-20261202-jvnbcp]])
- [x] S3 A store dir of our own with curiosity as its Hydra: dropped 2026-12-02 (Ank: curiosity is not to be the build machine; the sparks are). `hello` worked end to end before it stopped; the fixed-output seeding trick it found stays useful ([[EXP-20261202-k46pnt]])
- [x] S4 Speculative, only if S1-S3 fail: a store dir of exactly ten characters (`/var/tmp/s`), filled from cache.nixos.org by rewriting each NAR byte for byte (`/nix/store/<h1>` to `/var/tmp/s/<h2>`, the same length). Dropped 2026-12-04: S1 works
- [x] S5 GPU ([[EXP-20261202-paxkzz]]): CUDA from nixpkgs finds the host's `libcuda` in the chosen environment (nix-gl-host, or a bind to `/run/opengl-driver/lib`): the bind works, PyTorch at 18.6 TFLOP/s on the GB10
- [ ] S7 The sparks as build machines. Done: builds under proot-termux cost 2.3x on configure-heavy work, 1.4x on compiling ([[EXP-20261202-paxkzz]]); sharing works both through a signed file cache on Ceph and by `nix copy` over ssh into another spark's proot store ([[EXP-20261202-paxk6w]]); Ank chose the Ceph cache (ADR-0025, proposed), recipe and its limits from [[EXP-20261202-rabxdn]]. Remaining: S7a-S7d below
- [x] S6 Several sparks ([[EXP-20261202-p70j2j]]: proot-termux passes everywhere, same paths on lgspark1/4/5): the same flake gives the same paths on lgspark2 and substitutes there; never one store on NFS shared by two hosts (SQLite WAL; `use-sqlite-wal = false` at the least)
- [x] S8 Nix-based projects in SLURM jobs on the lab's cluster (x86_64 nodes; submit from hex, hal, max) ([[EXP-20261202-pfp5z8]]: nix-user-chroot in a job, sandbox on; GPU jobs [[EXP-20261202-psew1a]]: PyTorch at 12.5 TFLOP/s on an RTX 2080 Ti)

Open work, handed over 2026-12-02 (read `docs/lmb/compute.md` first; it has every recipe these
items refer to. Everything runs as kumar from rogue, through the ssh aliases; scripts go in a
yajna run before anything is probed):
- [x] S7a Prune script for the Ceph cache: `scripts/nix-file-cache-prune.py` prunes by effective age (the newest push among a path and everything cached that needs it), repairs dangling references, sweeps unnamed NARs after a day ([[EXP-20261202-szdwjv]]: exactly the predicted paths went, the rest stayed fetchable). Open: the age and the schedule, see S7e
- [x] S7b The guide's recipes are files: `docs/lmb/spark-nix.sh` and `docs/lmb/nix-job.sbatch` (copies with the prune script in `/cephfs/kumar/nix-tools/templates/`), using and filling the cache, moved to `/cephfs2/kumar/nix-cache` as the policy asks ([[EXP-20261203-07bzhm]]: a second job on another node got its shell from Ceph). Ceph quota for kumar still unknown (`getfattr -n ceph.quota.max_bytes /cephfs2/kumar`); 714 MB used after the test
- [ ] S7c rogue offloads aarch64-linux builds to a spark: an ssh store whose remote program is nix inside proot works for `nix copy` ([[EXP-20261202-paxk6w]]: wrapper `proot -b <store>:/nix nix daemon --stdio --force-trusted`, needs `daemon-trust-override`, paths must be signed). Untested as a *builder* (`builders = ssh-ng://lgspark4?remote-program=… aarch64-linux`), in particular without a sandbox on the spark and with rogue's nix-daemon (root) needing ssh access to kumar's account. The builder entry belongs in neusis' builders registry (`modules/registry/builders/`), opt-in for rogue; experiment first. Note the sparks' builds are not bit-identical to Hydra's (no sandbox)
- [x] S7d Decided 2026-12-03 (Ank): keep the Ceph cache (ADR-0025), keep the signing key on the shared home. Attic's data, server secret, admin token and client config from [[EXP-20261202-t0spmm]] deleted the same day (lgspark5's `/ssd/kumar/attic`, `~/.config/attic/`, the `attic-exp` work dirs)
- [x] S7e Prune schedule (Ank: every two weeks): kumar's crontab on lgspark5, `0 4 1,15 * *`, `--older-than 30 --apply`, log `/ssd/kumar/nix-cache-prune.log`; the command was checked dry from cron's bare environment. Ceph quota: 20 TB / 10M files, 97 GB used
- [x] N1 Report to Scientific Computing (Ank agreed 2026-12-03; email draft in `email-to-scicomp.md` beside REPORT.md in the scratch report dir, together with the namespace request; it leaves out the SLURM jobs on purpose): lgspark1's link at 5 Gbit/s; downloads from public caches fast or crawling (0.2-2 MB/s) per download, not tied to a host, lgspark4 most often ([[EXP-20261202-sq8s2g]]). Sent; answered 2026-12-03: (1) the userns/AppArmor request for nix-user-chroot is declined (attack surface, and agents misbehaving); (2) SciComp offers to add Nix as a default package on their Debian/Ubuntu systems, sparks included (the binary only, no daemon; see N2); (3) all sparks have 10 Gbit ports, some only reach ~5 for unknown reasons (building network is IT's); off-site traffic goes through a firewall run by IT and an external company, with no visibility on throttling
- [x] N2 Reply to SciComp (draft `reply-to-ivan.md` beside the email in the scratch report dir): thanks, the proot setup stays. Ank's call (2026-12-03): no nix-daemon on the sparks (it is global, not per user, and SciComp would not run one), and the Ceph cache stays personal, never listed in a system-wide nix.conf. A system Nix binary alone changes nothing: without the daemon or user namespaces it still needs proot to reach its store. Sent 2026-12-03 (Ank's version also asks for a `/flash` directory). Ivan's answer 2026-12-04: no system Nix; he offers system libraries if we would rather not build them; `/flash` (for workloads with hundreds of thousands of files, which Ceph handles badly, and backed up, unlike `/scratch`) now has `/net/flash/flash/kumar`, see D5; he will take a specific spark's port problem to IT, see N3
- [ ] N3 Network follow-up with SciComp: Ivan offers to debug a particular spark's port with IT. lgspark1 is the candidate (its link negotiates 5 Gbit/s, [[EXP-20261202-sq8s2g]]); a short reply naming it, with the `ethtool` speed, is Ank's to send
- [ ] D1 Draft conclusions waiting for Ank's approval (agent drafts, `review: pending`): [[EXP-20261202-jvnbcp]], [[EXP-20261202-jvnbjz]], [[EXP-20261202-p70j2j]], [[EXP-20261202-pfp5z8]], [[EXP-20261202-psew1a]], [[EXP-20261202-paxkzz]], [[EXP-20261202-paxk6w]], [[EXP-20261202-rabxdn]]; and ADR-0025 (proposed). The branch review [[REV-20261202-jv6te8]] has no threads; a human approves it
- [ ] D2 TMPDIR experiment [[EXP-20261202-kw4ca5]] (why home-manager agenix secrets vanish on rogue: macOS' dirhelper cleans `$TMPDIR` daily at 03:35 of files unread for 3 days): canaries were planted 2026-12-02 18:11; after 03:35 on 2026-12-03 run `notes/runs/RUN-20261202-kw4dfs/run.sh check` on rogue, record it in that run, conclude the experiment. If confirmed: (a) a fix in neusis, moving darwin home-manager agenix's `secretsDir`/`secretsMountPoint` out of `$TMPDIR` (with its test under `modules/tests/`), and (b) Ank reports it upstream to agenix (he wants to report it himself once confirmed; similar issues were searched during the experiment, see its page). **Check done 2026-12-03:** confirmed, draft conclusion on the EXP page (dirhelper deletes files whose modification time, and probably also access time, is more than 3 days old; an old access time alone does not trigger it). (a) done: `homeModules/secrets` puts darwin home secrets in `~/.config/agenix` and `agenix.d` (Ank's choice, mirroring Linux's `$XDG_RUNTIME_DIR/agenix{,.d}`), with a test; in effect since Ank's switch on rogue (2026-12-04: `~/.config/agenix` links to `agenix.d/2`, 21 entries). Left: (b) Ank's upstream report
- [ ] D3 Ceph mount (2026-12-04: Ank switched rogue, the share is mounted and `/Volumes/lmb/cephfs` lists; left: survive a reboot, then H3) ([[EXP-20261202-mvs0hr]], module `modules/agnosticModules/smb-mount.nix`): after Ank's `darwin-rebuild switch` on rogue, check `/Volumes/lmb/cephfs` links to the mounted share and survives a reboot, then run H3 (the tailnet drops: the launchd agent must notice the stale mount through its `timeout 15 ls` and remount). Do not retry a failing password: LMB accounts lock out
- [x] D4 (2026-12-04: Ank switched curiosity, the mount works) curiosity's Ceph mount at `/mnt/lmb/cephfs` is committed (3c9855e, merged 367ed49) and rekeyed (b8cf663); curiosity evaluates again (checked 2026-12-02). After Ank's switch on curiosity: check the share mounts on first access of `/mnt/lmb/cephfs`. Earlier, `mount.cifs` had to be called directly on curiosity (a missing helper); the module relies on cifs-utils in the system, so check that the automount works
- [x] D5 (2026-12-04: `/net/flash/flash/kumar` exists, NFS 4.2 on the sparks and NFS 3 on hex, 33 TB export; tested as the binary cache's home in [[EXP-20261204-eh53pk]]: reachable from the sparks, hex and cluster jobs, fetches 2.3-3.6x faster than from Ceph; moved there the same day on Ank's word, ADR-0027: copied with mtimes and verified, templates on Ceph and lgspark5's crontab updated, a spark and a cluster job see it, the Ceph copy removed) `/flash` ([[EXP-20261202-mnrzmy]]): the fast SSD NFS export exists (reached under `/net/<server>/flash`) but has no directory for kumar; Ank asked the admin. When it exists, rerun `notes/runs/RUN-20261202-mns01z/run.sh` and decide whether job data or spark stores belong there (never a shared store, ADR-0025)
- [ ] D6 Small fixes: `notes/runs/RUN-20261202-paxmsn/remote.sh` calls `deviceQuery` by name; cuda-samples 13 keeps it at `<out>/1_Utilities/deviceQuery/deviceQuery` (fixed in the cluster's `gpu-job.sh` already). Downloads from cache.nixos-cuda.org on lgspark4 were erratic (2.5 GiB in 2 h, then 5.8 GiB in 3 min): worth one timed retest before blaming the network
- [ ] D7 Tailnet: bbaum-pc-5 still advertises three whole /24s next to the /32s (written before the per-host policy); Ank prefers exact hosts only. Which hosts behind them are used is unknown: ask Ank before removing them (`ts-routes.ps1 -Remove`, then `neusis-ts-routes runxi bbaum-pc-5 --apply`). lgspark2 has been down since November; add it when it answers

Shared NFS home (after the store; not started. The same home is mounted on the aarch64 sparks and the x86_64 hex, hal, max and cluster nodes, so every item must leave the x86_64 machines untouched; test on lgspark4/5 and hex):
- [ ] H1 A hand-written `~/.bashrc` stub, never owned by home-manager, that enters the Nix environment only on an aarch64 spark and does nothing on every other machine of the cluster; `exec zsh` for interactive shells there instead of `chsh` (2026-12-04, [[EXP-20261204-evhv4d]], draft: a stub plus a launcher work on lgspark4/5 under a test root, non-interactive shells and hex untouched, ~3 ms; fallback to bash. Installing the line in the real `~/.bashrc` waits for Ank)
- [ ] H2 Per-host XDG directories (`~/.neusis/hosts/<host>/{config,data,state,cache}`) and `use-xdg-base-directories = true`, so the Nix profile, home-manager generations, GC roots and `~/.cache/nix` (report §4) never cross hosts or store layouts (2026-12-04, [[EXP-20261204-evhv4d]]: `nix profile` lands in the host's XDG state with `use-xdg-base-directories`; cache on `/ssd`. The shared home has an old dangling `~/.nix-profile` from 2026-10-19, removing it is Ank's call)
- [ ] H3 home-manager writes only through `xdg.configFile` into those directories; a `shared-home` home module asserts no `home.file` lands in the top of `~` (2026-12-07, [[EXP-20261204-ez0kmz]] draft: the assertion fires on `~/.zshenv`, but missed the cache home's `.keep` on `/ssd`, which home-manager links under `~` anyway; [[EXP-20261204-fb3e1p]] draft recommends a swapped `$HOME` in proot (layout B) instead, which needs neither)
- [ ] H4 Per-host state with a `switch on every spark` loop, against one state per class of spark that realises its profile on login; which is simpler and safe with each host's GC (2026-12-07, [[EXP-20261204-ez0kmz]] draft: one generation per spark; re-activating an unchanged one takes 0-1 s, so a switch loop is cheap)
- [ ] H5 direnv/nix-direnv: `direnv_layout_dir` per host, so `.direnv/` in NFS project folders never hands one host's store paths to another (2026-12-07, [[EXP-20261204-ez0kmz]] and [[EXP-20261204-fb3e1p]] drafts: a per-host `direnv_layout_dir` in the `/ssd` cache; no `.direnv/` in a project on NFS)
- [ ] H6 neusis: a standalone home `ank@lgspark1` (`targets.genericLinux`, a small bundle), a static `nix` per architecture under `~/.neusis/bin/<arch>/`, and tests (2026-12-07, [[EXP-20261204-fb3e1p]] draft: an ordinary home behind a proot launcher with a swapped `$HOME`; `reloadSystemd` a no-op, because activation inside proot otherwise reaches the real user systemd; legacy nix commands as a hard link to the static nix; agenix mounted by the launcher with a per-spark user key on `/ssd`, since host keys are root-only. Decided 2026-12-07 (Ank): layout B, ADR-0028; the cache signing key stays a plain file in the shared home so jobs keep pushing; the `/net/flash/flash` path stays in the docs. [[EXP-20261207-h8n9nd]] draft: new top-level directories stay per spark; `~/.ssh` and `~/.config/nix` are the binds back; a signed push works inside the swap; 0.17 s per login. Next: the neusis home and launcher module)

Then:
- [x] Ask Scientific Computing for the smallest change the experiments justify, in order of preference: users in `nix-users` with the daemon restarted (report §6); `/nix` owned by us on each spark (single-user install); an AppArmor profile that grants `userns` to nix-user-chroot only. Done as N1: the AppArmor profile was asked for and declined, the daemon is ruled out (N2); proot-termux stays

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
