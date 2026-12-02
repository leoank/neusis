---
id: EXP-20261202-jvnbjz
type: experiment
schema_version: 1
title: Does a current proot (5.5.0, termux fork) with the store on local disk run dev shells and build home-manager on lgspark1, and how slow is it?
project: PRJ-0001
status: concluded           # planned | active | paused | concluded | abandoned
review: pending
outcome: positive            # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-jvnbcp]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
Without user namespaces or a setuid runtime ([[EXP-20261202-jvnbcp]]), proot (ptrace) is the
only way for an unprivileged user on lgspark1 to see a real `/nix/store`, and so to use
cache.nixos.org. In the 2026-10-30 report (§5) nix-portable's proot (Alpine's static 5.4.0)
substituted fine but broke programs: `test -x` was false for an executable,
`makeWrapper` aborted the home-manager build, the Python dev shell could not import numpy, and
`file` found no magic database; with the store on NFS, an HM evaluation took 11 min. The
NixOS wiki names the `faccessat2` gap (proot PR #338) as the cause of the `test -x` failure
and suggests `PROOT_NO_SECCOMP=1` or the termux fork; #338 is already in 5.4.0, and proot
5.4.1 (clone3) and 5.5.0 (fchmodat2, AT_EXECFN) appeared in Sept/Oct 2026. Does a current
proot, or the store on local NVMe rather than NFS, make dev shells and home-manager work, and
how slow is it?

## Hypothesis and predictions
H1: the report's failures came from proot, not from NFS. If true, Alpine's 5.4.0 with the
store on `/ssd` still fails `test-x`, `pydev` and `hm-build`; if false (they pass on local
disk), NFS was the cause and the version matters less.
H2: `PROOT_NO_SECCOMP=1` changes the outcome: with seccomp acceleration off, proot traces
every syscall and its emulation of `faccessat2` is used. If true, 5.4.0-noseccomp passes
where 5.4.0 fails, at a higher time cost.
H3: 5.5.0 or the termux fork passes all tests where 5.4.0 fails.
H4: on local disk, a home-manager build that mostly substitutes takes minutes, not the 11 min
of the report; a from-source `hello` rebuild under proot takes several times its usual
~1 min.

## Plan
1. `bins/flake.nix` (in the run directory) pins nixpkgs to the test flakes' rev and gives:
   Alpine's `proot-static` 5.4.0-r2 (what nix-portable ships), proot 5.5.0 and termux
   `c0b2d09` as glibc builds with their libraries (termux without its 32-bit ARM loader), and
   `nixStatic` 2.35.6 from nixos-unstable `c555305`. (At the pinned rev `pkgsStatic.proot`
   fails in static talloc's large-file check, and the musl nix in `SYS_close_range`.)
2. `notes/runs/RUN-20261202-jxehjd/run.sh` copies them, the report's `pydev-test` and
   `hm-test` flakes (same locks) and `remote.sh` to `/ssd/kumar/proot-exp` on lgspark1 and runs,
   for each variant (5.4.0, 5.4.0 with `PROOT_NO_SECCOMP=1`, 5.5.0, termux) in a fresh
   store bound to `/nix`: `hello` (substitute and run), `test-x` (`test -x` with a nixpkgs bash),
   `file-magic`, `pydev` (import numpy, scipy, pandas, matplotlib), `hm-build` (the
   activation package) and `hello-rebuild` (`--rebuild`, i.e. a from-source build under proot).
   Each test is timed; `results.tsv` holds variant, test, status, seconds.

## Success criteria
A variant passes when all six tests do. If one passes, proot is a usable no-root path and the
phase's shared-home experiments build on it (S1 ticked); the times decide whether it is fit
for daily work or only for running prebuilt tools. If none passes, the logs say which syscall
or check fails, and S3 (a store dir of our own) becomes the main line.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-jxehjd]] four proot variants with fresh stores on `/ssd`: upstream 5.4.0 (with or without seccomp) and 5.5.0 fail `test -x`, the dev shell, home-manager and a rebuild; the termux fork passes all six

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.

proot works on lgspark1, but only the termux fork ([[RUN-20261202-jxehjd]]). With the store on
local disk, upstream proot 5.4.0 and 5.5.0 still report an executable file as not executable,
and that one bug breaks `makeWrapper` (so the home-manager build), the Python dev shell and
`configure`. Upstream 5.5.0 (October 2026) has not fixed it, and `PROOT_NO_SECCOMP=1` changes
nothing.
- H1 held: the report's failures came from proot, not from NFS.
- H2 was false: turning off seccomp does not help.
- H3 held for the termux fork only (`c0b2d09`, built without its 32-bit ARM loader): every
  test passed. A dev shell that imports numpy, a home-manager generation, and a from-source
  `hello` rebuild all ran under proot without root or user namespaces, using cache.nixos.org.
- H4: on local disk the times are fit for use. The dev shell took 5 min in a fresh store,
  most of it downloading. The home-manager generation took 20 s on top of that, because it
  shares much of the closure, against 11 min of evaluation alone on NFS in the report. hello
  rebuilt from source in 28 s.

For the project: proot-termux with a store on `/ssd/kumar` bound to `/nix` is the best no-root
option so far, because it uses the real binary caches. Open questions before relying on it:
whether long builds and GPU (CUDA) programs behave under ptrace, how much slower heavy
compilation is, how a login shell enters it (H1 of the shared-home work), and whether it
works the same on lgspark4/5. Not to repeat: upstream proot, any version or seccomp setting.
