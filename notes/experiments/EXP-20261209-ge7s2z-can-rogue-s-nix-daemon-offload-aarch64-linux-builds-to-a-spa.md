---
id: EXP-20261209-ge7s2z
type: experiment
schema_version: 1
title: Can rogue's nix-daemon offload aarch64-linux builds to a spark through an ssh-ng builder whose remote program is nix daemon in proot, reached with the fleet build key forced to that program?
project: PRJ-0001
status: concluded           # planned | active | paused | concluded | abandoned
outcome: positive             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-09
author: agent:claude
protocols: []
materials: []
tags: []
found: Can rogue's nix-daemon offload aarch64-linux builds to a spark through an ssh-ng builder whose remote program is nix daemon in proot, reached with the fleet build key forced to that program?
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
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv.
  from source on the spark in 43 s (H2), both outputs valid on rogue, unsigned (H3). rogue
  still fetched hello's build inputs into its own store first.

## Conclusion
*Draft by agent:claude, 2026-12-09, for Ank's review.*

**A spark works as rogue's aarch64-linux builder (S7c), through its nix daemon in proot,
reached with the fleet key forced to that daemon.**
- **H1:** a trivial build took 5 s.
- **H2:** hello compiled from source in 43 s, with nothing uploaded to the spark.
- **H3:** rogue keeps the unsandboxed outputs, unsigned.

**Caveats:**
- **Inputs are fetched twice.** rogue's daemon realises a derivation's inputs in its own store
  before dispatching the build, even with `builders-use-substitutes`. A large build costs rogue
  the download of its inputs as well.
- **No sandbox.** The spark builds without one, so its outputs are not bit-identical to
  Hydra's. That's acceptable for rogue's own builds, but a reason to keep the sparks behind
  curiosity in `speedFactor`, or for one-off use.
- **The key** is in kumar's `authorized_keys` on the shared home. `restrict` and the forced
  command make it start only the spark's nix daemon, and only where the wrapper exists (the
  sparks' `/ssd`). It is the fleet key, so curiosity and ghost001 hold it too.

**For a permanent builder entry (Ank's decision):**
- **Name resolution.** rogue's daemon (root) can't resolve the sparks' short names; only ank's
  `~/.ssh/config` maps them, and lab-internal names and addresses stay out of neusis. One way:
  root's ssh config gets `Host lgspark<N>` aliases from an agenix secret, or a file outside
  the repo.
- **The registry.** The builders registry then gets the sparks, opt-in for rogue, with
  `systems = [ "aarch64-linux" ]` and the host keys from `machines/lgspark.nix`.
- **The wrapper** must be on each spark used. lgspark1 and lgspark5 don't have it yet, and it
  could come from the home (proot-home) instead of a hand-written file.
