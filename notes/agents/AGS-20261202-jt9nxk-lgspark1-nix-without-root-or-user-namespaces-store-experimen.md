---
id: AGS-20261202-jt9nxk
type: agent_session
schema_version: 1
title: "lgspark1: Nix without root or user namespaces — store experiments, then shared-home experiments, written up as a phase; regenerate the repo's yajna skill"
model: claude-opus-5-5
harness: claude-code
session_id: dd19f2b9-9049-468a-90f4-cca36fb4e07c
host: rogue
started: 2026-12-02T17:07+00:00
finished: 2026-12-02T22:34+00:00
created_entities: [PHS-20261202-jt9nf7, EXP-20261202-jvnbcp, EXP-20261202-jvnbjz, RUN-20261202-jvnccm, REV-20261202-jv6te8, RUN-20261202-jxehjd, EXP-20261202-k46pnt, RUN-20261202-k46qd1, EXP-20261202-kw4ca5, RUN-20261202-kw4dfs, EXP-20261202-mnrzmy, RUN-20261202-mns01z, EXP-20261202-mvs0hr, RUN-20261202-mvs1bz, EXP-20261202-p70j2j, RUN-20261202-p70j5h, EXP-20261202-paxkzz, RUN-20261202-paxmsn, EXP-20261202-paxk6w, RUN-20261202-paxmah, EXP-20261202-pfp5z8, RUN-20261202-pfp5j1, RUN-20261202-pgkws3, EXP-20261202-psew1a, RUN-20261202-psewse, EXP-20261202-rabxdn, RUN-20261202-rae3w2]
edited_entities: []
outcome: done             # done | failed | aborted | pending
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
---

## Task
Brainstormed with Ank how to use Nix on lgspark1 without root or user namespaces (binary
cache, flakes, home-manager, an NFS home shared across the cluster), from the 2026-10-30
report and the NixOS wiki's no-root section. Ank asked to regenerate the repo's yajna skill,
write the ideas up as a new phase ([[PHS-20261202-jt9nf7]]), and run the store experiments
first, then the shared-home ones, before asking the admin for anything. Review
[[REV-20261202-jv6te8]].

## What happened
- Another agent works in `main`, so this work is in `yajna worktree PRJ-0001 lgspark-nix`
  (branch `neusis/lgspark-nix`); Ank allowed commits on the branch, the merge is theirs.
- The yajna input was already at upstream HEAD (0.48.0, bumped in 41ccebf); only the skill
  was stale and was regenerated (4f75c54).
- proot PR #338 (faccessat2, the bug the wiki names) was merged in 2022 and is in 5.4.0, the
  version that failed in the report, so S1 compares versions instead of assuming a fix.
- The probe ([[EXP-20261202-jvnbcp]]) found no setuid runtime and no usable `userns`
  profile; `/ssd` is the local store location. lgspark2 is still unreachable.
- `pkgsStatic.proot` does not build at the test flakes' nixpkgs (static talloc), and
  proot's own release binary is x86_64 only; the run uses Alpine's static 5.4.0 (as
  nix-portable does) and glibc builds of 5.5.0 and termux shipped with their libraries.
- Later the same day: the tailnet route tooling (`neusis-ts-routes`, exact /32s per host), the
  `smb-mount` module for the Ceph share (rogue committed; curiosity left uncommitted until
  `agenix rekey`), Nix in SLURM jobs including GPU, the agents' guide `docs/lmb/compute.md`,
  and the cache work: Ank chose a signed file cache on Ceph (ADR-0025, proposed), whose
  follow-ups ([[EXP-20261202-rabxdn]]) showed a file cache needs whole closures and that pruning
  must remove whole closures.
- Internal addresses were scrubbed from notes and logs and the branch history rewritten twice
  at Ank's request; keep them out (the guide says so).
- Finished 2026-12-02 when Ank asked to merge to main. Everything still open is on the phase as
  S7a-S7d and D1-D7, written for the next agent to pick up.
