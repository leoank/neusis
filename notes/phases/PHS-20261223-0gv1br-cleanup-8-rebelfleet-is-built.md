---
id: PHS-20261223-0gv1br
type: phase
schema_version: 1
title: "Cleanup 8: rebelfleet is built"
project: PRJ-0001
status: done
since: 4a1b35db7a1498ff34655b2bbb52498c04cfa205
until: c419910976f44f82287f59c3be5eefaf59442050
commits: [444fe3b2aa097b81176559102843fae5a60e7ee1, 9c5f21de24af6dee612945bf03ad20b8949101b4, ebd49013e283dd5b39ad990265f2e431c0acbe41, 46f3e5eb6994d8042bcba6c1d57a6ea0ee232c48, 08417d9dd7b9b9fbdeb5ba683f4253f054b4616d, f00aeb3ac7ffb8f83fb885d7d601bfd9cefee27d, e96c2abf217a4513d703e44988931b283f0597ac, 1163ab5f6861336c3feac9a58c77137d776246ee, 21c996e3582717db401470ae4d27fa1a67405298, 956716dfb821107f9d969bae2da9068e797f08ba, 9d1d6aab9491def1323ed14a16ec71853277c25b, 288466a8c5d64e45bdcf78c2869bdc91c84ff974, a4c464d7c8752e830cd1d364c76f9103f42f1573, 7c3356528659ffcaa15a955ae361b93f899be325, 7c64e9c21ec9eb28e8caab85bfe5b26be26707d4, 835d8bfc4e9a33cafdbc452315266ddb267013cd, 21eb205381fa9b1cb0da6762e47df729f1816641, 53782db9b54e6d77838da83a38b7e01924d4e4ae, 3134132f2a3c178d1ee50e63f873d5b4302efaf7, 61458f70c51636a5b711e653f6ae0040e8ec4f5a, 9e89470256d715f25a018b15b5e2f45f343125c5]
created: 2026-12-23
author: agent:claude-neusis-cleanup
tags: []
---

## Goal
rebelfleet's `main` builds the same fleet, and no machine follows it yet. `docs/cleanup-plan.md` §5, phase 8; ADR-0038.
Check: T0 and T1 in rebelfleet; `fleet-diff` between the two exports with an expected list Ank has read.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] Ank: renamed `master` to `v1`, made the repository private (`main` comes with its first push)
- [x] The experiments of plan §6 this phase names, but for what only the cutover shows
- [x] The repository scaffolded by `neusis repo init`, with its inputs and neusis's following them
- [x] `fleet/` copied, the deploy branches per lab, the `canary` groups of cslab and lmb
- [x] Its notebook, runbooks, ADRs and `AGENTS.md`
- [x] Secrets, cloud stacks and their state
- [x] CI on self-hosted runners
- [x] The four readers of a private repository

## Notes

- rebelfleet is built in `~/workspace/hub/leoank/rebelfleet` and has been on GitHub since 2026-12-24, private, its main the default branch; no machine follows it. What comes from
  neusis's `fleet/` is copied by `scripts/port-fleet.sh` to its branch `ported`, which its main merges,
  so that what changes in `fleet/` until the cutover can be brought over again.
- Before its address and branches changed it was the same fleet: all homes but rogue's and all four
  stacks equal, the three systems different by the list of the flake's inputs in the registry, and
  rogue's home by the path of `secrets/` in `neusis-ts-authkey`. The one thing found wrong was
  nitya's `neusis.follows = ""`, which meant this repository. What may differ since is in
  rebelfleet's `docs/cutover-expected.txt`.
- [[EXP-20261224-fmgs09]]: the four readers of a private repository with one read-only ssh deploy key.
  Shown against GitHub; comin only against a server in a VM. ADR-0053, proposed.
- Fixed in neusis on the way: a fleet's tests lacked the helpers of the library's capabilities; two
  VM tests of phase 7, one that failed on a fast machine and held canary, one that did not evaluate
  in a fresh checkout.
- GitHub's Free plan has no rulesets and no environments on a private repository: neither the rule
  that only the bot moves `deploy/*`, nor the environment that keeps the bot's signing key to jobs
  on `main`. Ank stays on Free (2026-12-24), so the key
  is a secret of the repository, and the machines' check of signatures is what guards the branches. Hosted macOS runners were short all day (two pipelines lost rogue's
  build to it), which speaks for D12.
- CI, by Ank (2026-12-24): on spirit, the sparks and curiosity, not on ghost001, and on rogue while it is
  awake. [[EXP-20261224-g96vxj]]: the runner starts on all of them without root. Two things follow for
  the workflows: cslab's and lmb's groups are promoted once the shared tests pass, without waiting for
  rogue; and a group whose machine has not been built yet is waiting, which is no alert.
- The deploy key is in rebelfleet since 2026-12-24 (Ank made it and rekeyed), as `fleetDeployKey` of the
  three systems and the seven homes that follow the repository. That answers the question of plan §6
  before step 6: `agenix rekey` in rebelfleet added those ten files and left every other rekeyed file
  as it was, new paths and all.
- The rekey showed a warning that was neusis's own: an agent in a jail (Linux) had no version, so
  home-manager took curiosity's OpenCode 2 for OpenCode 1. It decides only its warnings by that; the
  files it writes were right.
- CI (step 8) is written and not yet run on a machine. In neusis: `neusis.runner` (ADR-0054, proposed),
  and the `ci-runner` bundle on spirit (three jobs), the sparks, curiosity and rogue; nothing else
  changes on any machine by `fleet-diff`. In rebelfleet: the workflows and `docs/ci.md`, off until the
  repository variable CI is `on`. Tried on a clone with a remote of its own: cslab's and lmb's groups
  move after the tests, anklab's `canary` waits for rogue.
- The jobs that hold the bot's keys stay on GitHub's runners: on spirit the lab's administrators are
  root. So the scheduled promotion runs every six hours in place of every hour, for the free minutes.
- The bot's signing key exists only as neusis's secret and cannot be copied, so rebelfleet needs one of
  its own, among the signers before the first machine moves.
- `move-pins` is there for releases only: rebelfleet pins no tag. comin's is neusis's.
- The trial ([[RUN-20261224-m5qekj]]): spirit runs rebelfleet's tests in 76 s, and lgspark1 built
  ghost001's system. neusis's gates, which are more work, took half an hour to an hour on GitHub's runners (runs 51599925167 and
  51632161319), when a Mac is free.
- Documents (appendix D): the runbooks and the twenty decisions about machines are copied by
  `port-fleet.sh`. The decisions keep their numbers, so there is no table of old and new ones, against
  the plan: new ones in rebelfleet start at 0101, and a reference to one that stayed says neusis.
- CI is on in rebelfleet since 2026-12-24, and its first whole pipeline passed at the second attempt
  ([[RUN-20261224-m5qekj]]). The bot has a signing key of its own there, in place of neusis's among the
  signers. Not seen yet: a job that waits for rogue to wake, the daily input update, a runner after a
  reboot.
- Ank read `cutover-expected.txt` (2026-12-24): fine. Of the stacks, `oci-images` is left out of the live
  plan: it would build the image first, and `fleet-diff` has all four stacks equal to neusis's.
- The live plans from rebelfleet (Ank, 2026-12-24): `oci-anklab` and `grafana-cloud-leoank` without
  changes; `cloudflare-leoank` would set `include_shadow_metadata = false` on its two DNS records and
  nothing else. That is the provider's, 5.27.0 now and 5.19.1 when neusis last ran it, and not the
  move's: the stack is the same derivation in both repositories, and the state the same file. Not
  applied.
- The bot's update of neusis was started by hand and went through: bumped, gated, landed on rebelfleet's
  main with its own signature, and promoted (runs 51678116652 and 51678967365).
- Left for the cutover to show: comin against GitHub with the deploy key, the key as a secret on a real
  machine, a job that waits for rogue to wake, a runner after a reboot.
- The pre-review raised fourteen threads, three of them serious: comin would have refused rebelfleet for
  good, a job's token could be read on spirit, and no switch reached a running Linux runner. Each is
  mended or answered; the machines get the runner's part with the next neusis.
- The comparison with an expected list holds for neusis 419caec and rebelfleet 8ce03c9 and what came of
  them on 2026-12-24 with the same lock. So the daily update is paused (`UPDATE_INPUTS_PAUSED`, Ank)
  until the last machine has moved: from the first bump on, the two repositories are on other packages.
- GitHub will give the runners no jobs from about 2027-01-09, unless nixpkgs has 2.339 by then.
