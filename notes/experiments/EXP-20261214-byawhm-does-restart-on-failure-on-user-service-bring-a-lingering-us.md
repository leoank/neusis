---
id: EXP-20261214-byawhm
type: experiment
schema_version: 1
title: Does Restart=on-failure on user@.service bring a lingering user's manager and services back after the kernel OOM killer kills it, and does systemd-oomd on user slices act before the kernel OOM killer on a machine without swap?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-14
author: agent:claude
protocols: []
materials: []
tags: [lab, systemd, oom]
review: approved
approval: {by: ank, on: 2026-12-23}
found: Does Restart=on-failure on user@.service bring a lingering user's manager and services back after the kernel OOM killer kills it, and does systemd-oomd on user slices act before the kernel OOM killer on a machine without swap?
---

## Question

On spirit (1.5 TB RAM, no swap) the kernel OOM killer fired 918 times in four days
(2026-12-10..13), mostly on other users' processes. On 2026-12-11 21:52 and 2026-12-12 13:00 it
also killed ank's `user@1001.service` (the manager, then `Failed with result 'signal'`), and with
it saarthi-node and sandhi. Linger only starts `user@` at boot; nothing restarts it, so the
services stay down until the next login. Two changes are proposed for the lab repo
(carpenter-shen-lab/neusis) on oppy, spirit and karkinos, and each rests on an assumption:

1. `Restart=on-failure` on `user@.service`: does systemd restart a lingering user's manager after
   the kernel kills it (by SIGKILL and by a real OOM kill), are the user's enabled services back
   with it, and does a burst of kills hit the start limit?
2. `systemd.oomd.enableUserSlices` (ManagedOOMMemoryPressure=kill on `user-.slice`): with no
   swap, does systemd-oomd kill the cgroup under pressure before the kernel OOM killer does, and
   which cgroup does it kill (one session or service, or a user's whole `user@` service)? The
   lab's oppy config says "do not configure whole-user OOM group killing".

## Hypothesis and predictions

H1: Restart=on-failure brings `user@` back. Predict: after `kill -9` of the manager, and after a
kernel OOM kill of it, `user@1000` is active again and its default.target service runs within
~5 s; without the setting it stays failed. A burst of more than 5 kills within 10 s stops it
(StartLimitBurst=5) unless RestartSec spaces the restarts.

H2: oomd helps only when memory fills slowly. Predict: a fast anonymous hog is killed by the
kernel (oomd's 20-30 s pressure window is too slow); a slow fill that makes the kernel thrash the
page cache is killed by oomd, which kills the hog's own session scope, not another user's
`user@`.

## Plan

1. A NixOS VM test on the lab's nixpkgs (a32edd7, nixos-26.05), built on spirit/oppy (KVM):
   - `restart` node: `user@` with Restart=on-failure, lingering alice with a user service;
     kill -9 the manager; then a root hog at oom_score_adj -1000 so the kernel OOM-kills alice's
     processes; then six kills in a row.
   - `control` node: the same without Restart; the manager stays down.
   - `oomd` node: enableUserSlices; lingering alice; bob runs a fast hog, then a slow thrasher,
     each in a session scope; read who killed what from the journal.
2. Record the timings and the kill sources in the run.

## Success criteria

H1 holds if `user@1000` and alice's service are active again after both kill kinds on `restart`
and stay down on `control`. H2's question is answered either way by which killer acted and which
cgroup it took; the PR enables oomd only if it acts on some realistic case without taking another
user's `user@`.

## Runs

  lingering user's manager and services back after kill -9 and after a kernel OOM kill (stock
  stays failed), RestartSec=5s survives a burst that hits the start limit at the 100 ms
  default; oomd on user slices killed nothing, the kernel acted first in every case (no swap)

## Conclusion

Draft, for review. H1 holds: with `Restart=on-failure` on `user@.service` the manager of a
lingering user, and its enabled services, come back after the kernel kills it (0.2-0.8 s, or
about 5.7 s with RestartSec=5s), where the stock unit stays `failed` until the next login. The
100 ms default RestartSec meets StartLimitBurst=5 per 10 s on the sixth quick kill
(`start-limit-hit`, down for good), and spirit's OOM storms run to 17 kills a minute, so the lab
change is `Restart=on-failure` with `RestartSec=5s`.

H2's question has a negative answer: on machines without swap, `systemd.oomd.enableUserSlices`
does not act. The user slice's memory pressure peaked at 2.2% (avg10) while the kernel killed the
hog within 2-21 s; oomd needs 80% held for its duration window. spirit's own pressure agrees
(about 2% of the time stalled over 20 h with 189 kernel OOM kills). Enabling it would change
nothing now, and where it did act (with swap added later) it would kill under the whole
user.slice, which the lab's oppy config asks not to configure. It is left out of the PR unless
the user decides otherwise.
