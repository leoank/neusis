---
id: EXP-20261209-ge7s2z
type: experiment
schema_version: 1
title: Can rogue's nix-daemon offload aarch64-linux builds to a spark through an ssh-ng builder whose remote program is nix daemon in proot, reached with the fleet build key forced to that program?
project: PRJ-0001
status: planned           # planned | active | paused | concluded | abandoned
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-09
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
Phase item S7c: rogue (aarch64-darwin) offloads aarch64-linux builds to curiosity and ghost001
today. curiosity is often offline, and ghost001 is slow (4 OCPUs). The sparks have 20 Arm
cores each, but no root, no sandbox, and nix only inside proot as `kumar`
(EXP-20261202-paxkzz).

EXP-20261202-paxk6w showed `nix copy` works into an ssh store whose remote program is
`proot … nix daemon --stdio --force-trusted`. Can rogue's nix-daemon use the same route as a
*builder*?
- It runs as root and reaches its builders with the fleet key `/etc/nix/remote-build-key`.
- On the spark, that key goes into kumar's `authorized_keys` (on the shared LMB home) as
  `restrict,command="<wrapper>"`, so it can only start the spark's nix daemon. The wrapper lives
  on the spark's `/ssd`, so on hex or the cluster the forced command fails. Ank chose this,
  2026-12-09.

Does a build sent this way run on the spark, and does its output land in rogue's store? Do the
spark's inputs come from the caches rather than being uploaded from rogue? How long does a
real compile take?

## Hypothesis and predictions
- **H1: a trivial build is offloaded.** An aarch64-linux derivation unique to the run, built on
  rogue with only the spark as builder (`--builders`, `--max-jobs 0`), runs on lgspark4 and its
  output is valid in rogue's store. Its content names the spark's kernel (`uname`). If false:
  the ssh handshake fails (key, forced command, host key or name), or the remote daemon refuses
  the build (trust) or cannot run it (no sandbox).
- **H2: a real compile is offloaded and is fast.** GNU hello, made to rebuild from source with
  a nonce, builds on the spark in under 2 minutes. Its sources come from cache.nixos.org on the
  spark side (`builders-use-substitutes` is on in rogue's nix.conf), and rogue uploads only the
  derivations.
- **H3: rogue accepts unsandboxed results.** rogue keeps an output built without a sandbox by
  a remote builder. The build hook imports outputs without checking signatures, so nothing
  needs signing.

## Plan
1. **Setup on lgspark4:**
   - write `/ssd/kumar/.neusis/bin/nix-daemon-build`: `proot -b <store>:/nix nix daemon --stdio
     --force-trusted`, with `daemon-trust-override`, `sandbox = false`, `store = local`, and the
     lab cache and public caches as substituters;
   - back up `~/.ssh/authorized_keys`;
   - append the fleet key's public half (`modules/secrets/common/remote-build.pub`) as
     `restrict,command="/ssd/kumar/.neusis/bin/nix-daemon-build"`.
2. **H1:** `nix build --builders "ssh-ng://kumar@<address> aarch64-linux /etc/nix/remote-build-key
   4 1 big-parallel,benchmark - <host key>" --max-jobs 0` of `runCommand "s7c-<nonce>"`
   writing `uname -a`. The address is read from `ssh -G lgspark4` at run time and never
   written to the repo or the outputs. Record the exit, the "building … on" line and the
   content.
3. **H2:** the same for `hello` with a nonce attribute: time it, and record the log lines
   about copying to the builder and substituting.
4. **H3:** `nix path-info` of both outputs on rogue: valid; signatures, if any.
5. **Cleanup:** the authorized_keys line and the wrapper stay, as the route a builder entry
   would use. Removing them is two lines, noted in the run. The outputs stay in rogue's store
   until its GC.

## Success criteria
- H1: exit 0, the build log names the ssh-ng builder, and the output says aarch64 and lgspark4.
- H2: hello from source in ≤ 2 min, with no compile on rogue (it can't anyway).
- H3: both outputs valid in rogue's store.
- A failure is diagnosed to a cause (key, sshd, trust, proot, nix), not just recorded.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261209-ge7t34]] (planned) setup on lgspark4, then a trivial build (H1) and hello from
  source (H2) with only lgspark4 as builder, outputs checked in rogue's store (H3).

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
