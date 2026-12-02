---
id: PRJ-0001
type: project
schema_version: 1
title: neusis
status: active            # active | paused | concluded | moved | archived
code: .               # code/<name> here, or a repository URL once it moves out
created: 2026-11-03
author: ank
tags: []
---

## Introduction
neusis is the flake that configures Ank's machines and the library other fleet repos
build on: NixOS, nix-darwin and home-manager modules, opt-in feature bundles, per-user
home bundles, registries of machines, users, builders and deploy groups, agenix-rekey
secrets, terranix stacks for the cloud hosts, and the `neusis` Go CLI that scaffolds
consumer repos and deploys cloud machines. It is written here rather than taken off the
shelf because the fleet spans macOS and Linux, a lab mesh and cloud hosts, and no
existing config library covers that with per-user opt-in and one test ladder.

Until 2026-11-03 the engineering record was `docs/porting.md`; it is frozen as history
and this notebook, `docs/architecture.md` and `docs/decisions/` carry on from there.

## Progress
What is planned and how far it has got, as a checklist: one item per milestone, ticked
when it lands. Add items as plans change; keep the done ones. `yajna tasks` lists the
open items with the rest.
- [x] Dendritic port: the v1 tree archived to `old_modules/`, the flake-parts tree live under `modules/` (2026-10-06)
- [x] nixpkgs / nix-darwin / home-manager 26.05 (2026-10-06)
- [x] Test ladder T0–T3: nix-unit suite, flake checks, NixOS VM tests, CI (2026-10-06)
- [x] Cloud machines with terranix, M1–M8: ghost001 live on OCI (2026-10-24)
- [x] Auto-updates M1–M5: signed, gated pull updates with comin; rogue is the canary (2026-10-30)
- [x] yajna notebook for neusis (2026-11-03)
- [ ] Worktree reorganisation: rework `main`, then start parallel work in fresh worktrees from it
- [ ] Unattended deploys on rogue succeed end to end (activation failures of 10-30 and 11-01)
- [x] darwin001: the age secret that fails T1 (`path … darwin001 is not valid`), or its removal from the repo (removed with the kumarank user, 2026-12-01)
- [x] Auto-updates on ghost001: comin on `deploy/stable` and `testing-ghost001`, enrolled through the testing branch
- [ ] Auto-updates M7: attic binary cache, CI pushes and hosts substitute
- [ ] Auto-updates M8: ntfy alerts
- [x] kalam-zero 1: `_flavors/zero`, `packages.kalam-zero` and the portable `kalam-zero-init`, checked for store paths and loaded headless (ADR-0016) (since c7b40fa)
- [x] kalam-zero 2: built-in fallbacks for the plugin shortcuts (pickers, grep, netrw, sessions, diagnostics, LSP, OSC 52, statusline), each exercised headless (since c7b40fa)
- [x] kalam-zero 3: CI runs the headless test on Neovim 0.8, 0.9, 0.10 and 0.11 release builds ([[EXP-20261103-g9kpxs]]) (since a47b91b)
- [x] kalam-zero 4: inline mini's editing set, mini.pick and mini.clue into init.lua, active on 0.10+ (ADR-0018, replaces the bundle) (since 84ac318)
- [x] kalam-zero 5: the rolling `kalam-zero` GitHub release and `docs/kalam/zero.md` (since f5e33ee)
- [ ] Mail 1: `hmBundles.mail` on rogue: four accounts synced by mbsync, indexed by notmuch, read in aerc, with `homeModules.mail-sync` and the password secrets (ADR-0019)
- [ ] Mail 2: real passwords in the secrets, Cambridge signed in through oama ([[EXP-20261106-2s4hg4]]), all four accounts syncing on rogue
- [ ] Mail 3: agents read mail through notmuch and draft or send replies
- [ ] Stable signing 1: darwin binaries signed at activation with `rcodesign` from agenix-held self-signed keys (root-only key for kanata, a home key for saarthi's node and kitty), so macOS keeps their grants across rebuilds; an ADR first ([[EXP-20261123-gmpz81]] showed the requirement stays the same)
- [ ] Stable signing 2: a kanata rebuild on rogue keeps Input Monitoring without touching System Settings
- [ ] agenix on darwin: the job runs once per load and recovers from a killed run (`keepalive.nix` + `wrapper.nix` from [[EXP-20261124-g1ym5w]] as a neusis module), checked by a switch of rogue
- [ ] [[PHS-20261202-jt9nf7]] Nix on lgspark1 without root or user namespaces: binary cache, flakes and home-manager in an NFS home shared by the cluster; experiments first, then an admin request

## Open questions
- Does TCC keep a real grant (Input Monitoring, Local Network, App Management) for a binary re-signed by rcodesign after a rebuild, and does rcodesign sign kitty.app's nested frameworks cleanly? ([[EXP-20261123-gmpz81]] checked only the requirement)
- Does comin's darwin module survive nix-darwin removing the `activate-user` stub? (auto-update spec R1)
- Can a host evaluate from comin's checkout with no master identity? (R2)
- Do comin retention and `nix.gc.automatic` agree? (R6)
- Does attic keep our own signatures on pushed paths, so hosts can trust only our key? (R8)
- Should darwin001 be fixed or removed? Removed, with the kumarank user (Ank, 2026-12-01).
- Why does oama keep asking ank for a keychain password on rogue? Not reproduced from an agent shell (read and refresh with no prompt, item ACL trusts /usr/bin/security, no keychain timeout); seen again at ~23:17Z right as a token refresh rewrote the item (agent:claude 2026-11-06 22:14 and 23:18 log lines); needs the dialog wording; cause found 2026-11-07: -U -T rewrites the access list on each refresh, fixed by oama-keychain-update.patch (agent:claude 2026-11-07 log)

## Design
The architecture is `docs/architecture.md` and its decision records are
`docs/decisions/`; here, only the few choices
a reader must know before touching the code.

- `flake.nix` is generated by flake-file: declare inputs next to the code that uses them and run `nix run .#write-flake`.
- Every `.nix` under `modules/` is a flake-parts module picked up by import-tree; a `_` prefix keeps a file or directory out.
- Agnostic system modules dispatch on `options ? systemd` / `options ? launchd`, never on `mkIf` over a platform attribute.
- Features are opt-in per user or per machine, never forced through shared defaults.

## Lessons
What was tried and dropped, and why, so nobody tries it again.

- Several `tailscaled` daemons for concurrent tailnets: Linux-only and breaks exit nodes; an application-level proxy (`docs/tailmux-proxy-spec.md`) is the path instead.
- beads (`bd`) for agent task tracking: used too little to earn its hooks; removed 2026-10-06 and 2026-11-03.
- The pre-2026-11-03 gotchas, with their rationale, are in `docs/porting.md` (*The single most important rule*, *Other gotchas worth memorizing*).

## Experiments
One line per experiment after its link, what it asks and what came of it; `yajna validate`
rejects a bare link here. Newest last.
- [[EXP-20261103-g9kpxs]] can nixvim emit kalam-zero's init.lua? Yes, with five options; the file passes the headless test on 0.8.3–0.12.4 (concluded positive, draft for ank)
- [[EXP-20261106-2s4hg4]] can oama sign ak2396@cam.ac.uk in to Microsoft 365 IMAP and SMTP with Thunderbird's client id? Sign-in, IMAP and renewal yes; SMTP from aerc still to try
- [[EXP-20261123-gmpz81]] does rcodesign, signing from a self-signed PEM key, give every build the same designated requirement? Yes: identifier + certificate root, embedded, no cdhash (concluded positive, draft for ank)
- [[EXP-20261124-10vsty]] does an image edited in place show its new contents in kalam after dropping snacks' cache and loaded images? Yes headless: a JPEG's conversion goes stale, a PNG has none (concluded positive, draft for ank); the redraw in kitty is a todo
- [[EXP-20261124-g1ym5w]] why does agenix's darwin job rerun every ~10 s and wedge after a killed run, and does KeepAlive {SuccessfulExit=false} plus a wrapper clearing unfinished generations fix both? Yes: upstream's `Crashed = false` reruns it; the fixed job runs once per load and the wrapper heals a killed run (concluded positive, draft for ank)
- [[EXP-20261201-fsf3ac]] Does a TPM2 key slot (PCR 7, with and without a PIN) unlock LUKS2 on curiosity, and is PCR 7 stable across reboots and Windows boots?
- [[EXP-20261201-gn4g57]] Does libfprint master (goodixmoc) enroll and verify a finger on curiosity's Goodix 27c6:6090, and does Windows Hello keep working afterwards?
- [[EXP-20261202-gzgcaw]] Does neusis.deskflow work headless: rogue as a launchd server, curiosity as a GNOME Wayland client, TLS pinned, layouts switched at runtime?
- [[EXP-20261202-ns5adb]] Can curiosity boot NixOS through lanzaboote with its own Secure Boot keys next to Microsoft's, and does Windows Hello work again with Secure Boot on?
- [[EXP-20261202-jvnbcp]] What does lgspark1 offer an unprivileged user to put a Nix store at /nix/store, and where can a persistent local store live?
- [[EXP-20261202-jvnbjz]] proot on lgspark1 with the store on local disk: only the termux fork passes (dev shell, home-manager, from-source build); upstream 5.4.0/5.5.0 break `test -x`
- [[EXP-20261202-k46pnt]] abandoned (curiosity is not to be the build machine): hello built there for a store dir of our own and ran natively on lgspark1; fixed-output sources can be seeded from cache.nixos.org
- [[EXP-20261202-kw4ca5]] What deletes home agenix secrets from rogue's $TMPDIR (agenix.d), on what rule, and why did some survive?
- [[EXP-20261202-mnrzmy]] What is /flash on the sparks and the other scientific computing machines, and can it hold a Nix store, its database and caches?
- [[EXP-20261202-mvs0hr]] Can a launchd agent on rogue mount the lab's Ceph SMB share with the password from the login keychain, unattended, and come back after the tailnet drops?
- [[EXP-20261202-p70j2j]] proot-termux works on lgspark4 and lgspark5 as on lgspark1, with the same store paths on all three
- [[EXP-20261202-paxkzz]] Under proot-termux on a spark, how much slower is a heavy compile, and do CUDA programs (deviceQuery, saxpy, PyTorch) run on the GB10 from cache.nixos-cuda.org?
- [[EXP-20261202-paxk6w]] Can one spark build under proot and the others fetch the result from a signed cache on Ceph, or over ssh straight into their stores?
- [[EXP-20261202-pfp5z8]] flakes run in SLURM jobs: AlmaLinux nodes allow user namespaces, so nix-user-chroot gives a real /nix with the build sandbox, store per job in SLURM_TMPDIR
- [[EXP-20261202-psew1a]] CUDA from the CUDA cache runs in SLURM GPU jobs under nix-user-chroot: PyTorch at 12.5 TFLOP/s on an RTX 2080 Ti
- [[EXP-20261202-rabxdn]] the Ceph file cache as lab default: concurrent pushes and SLURM jobs fine; a file cache needs whole closures, pruning must remove whole closures, a mistyped path becomes an empty cache
