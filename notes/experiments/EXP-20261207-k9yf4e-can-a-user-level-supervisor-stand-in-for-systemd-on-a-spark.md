---
id: EXP-20261207-k9yf4e
type: experiment
schema_version: 1
title: "Can a user-level supervisor stand in for systemd on a spark: does a daemon started detached from the launcher survive logout and a dropped ssh, and how do dinit and process-compose handle ordering, restarts and cost inside proot, against systemd --user itself?"
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261207-h8n9nd]
created: 2026-12-07
author: agent:claude
review: pending
protocols: []
materials: []
tags: []
---

## Question
ADR-0028's spark homes run home-manager inside proot, which has no systemd. Ank wants the
saarthi node there, and home-manager's other user units (atuin, qmd-reindex) are inert. The plan
(2026-12-07) is a neusis option that translates `systemd.user.services` into a user-level
supervisor's configuration, started by the launcher. Before any of it is written, four
assumptions need checking on a spark:
- `systemd --user` itself cannot run inside proot;
- a daemon started detached from a login survives the end of every session (Linger is off,
  logind's `KillUserProcesses` is at Ubuntu's default "no");
- which of dinit and process-compose does ordering and restarts inside proot;
- what each costs.

## Hypothesis and predictions
- H1 `systemd --user` inside proot fails to start, or runs without reaching `running`. It has
  its own `XDG_RUNTIME_DIR` and an empty unit path, so it starts nothing of the host's. Its
  cgroup subtree comes only from the system manager's `user@.service`.
- H2 Processes started with `setsid nohup` from an ssh session survive two cases: the session's
  normal logout, and the ssh client being killed. They keep beating while kumar has no session
  at all, shown by the real user manager restarting after the window. Under proot, dinit's and
  process-compose's daemons survive too.
- H3 Both supervisors run a oneshot to completion before the daemon that depends on it. Both
  restart a killed daemon within a few seconds. Both answer status queries from a new proot
  over their unix socket.
- H4 Idle, each supervisor with its proot costs under 30 MB and almost no CPU.

## Plan
1. `notes/runs/RUN-20261207-ka0h6n/run.sh` from rogue, on lgspark4 under `/ssd/kumar/sup-exp`.
   `remote.sh` does the work there, with dinit 0.22.0 and process-compose 1.110.0 from neusis'
   nixpkgs pin. Steps:
   - the systemd probe;
   - session 1 starts a bare heartbeat, dinit and process-compose, then logs out;
   - session 2 starts another heartbeat and is killed from rogue;
   - 150 s with no session;
   - the heartbeats' gaps, and whether the real user manager restarted;
   - ordering, status, restart and cost;
   - cleanup.

## Success criteria
- **If H2 holds,** a supervisor started by the launcher can carry the home's daemons. Pick
  the supervisor on H3 and H4; dinit is preferred if both pass, because its model is closest to
  the units translated.
- **If H2 fails,** no user-level supervisor helps without Linger, and the daemons need
  SciComp (Linger or a cron `@reboot`).

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261207-ka0h6n]] systemd --user probe, survival without a session, dinit and process-compose on lgspark4, plus two follow-ups; systemd --user does not start, detached daemons survive with no active session, dinit and process-compose both order and restart, dinit at 3 MB against 48 MB

## Conclusion
*Draft by agent:claude, awaiting review.* A user-level supervisor started detached from the
launcher can carry the spark homes' daemons. dinit is the one to use.
- **H1 held, more strongly than predicted.** `systemd --user`, with its own runtime directory
  and an empty unit path, exits 1 at once without a word, even at debug level. It does the same
  outside proot, so started by hand it does not run on the sparks at all. Nothing was left
  running.
- **H2 held** (followup2).
  - One session started a setsid heartbeat and dinit (inside proot), was kumar's only session,
    and logged out normally.
  - For the next 151 s the only session was that one, in state `closing`. Both heartbeats beat
    throughout, the biggest gap 3 s at a 2 s beat.
  - In run.sh, a heartbeat started from an ssh whose client was killed survived too.
  - Logind (KillUserProcesses at Ubuntu's default "no") leaves a logged-out session `closing`
    while its processes live. **Side effect:** kumar's real user manager keeps running as long as
    the supervisor does (it did not restart over the window).
  - **Not covered:** a reboot, or an admin changing logind, ends them. The launcher must start
    the supervisor again at the next login when it is not running. A user crontab `@reboot`
    could bring it back sooner.
- **H3 held for both.**
  - Each ran its oneshot to completion before the daemon that depends on it.
  - dinit restarted a killed daemon in 1 s, process-compose in 3 s (its 2 s backoff).
  - From a new proot, `dinitctl list` showed boot, prep and daemon with the daemon's pid, and
    `process-compose process list` answered over its unix socket (followup).
- **H4 held for dinit, not for process-compose.** After 3.5 minutes idle: dinit 3 MB and its
  proot 2 MB; process-compose 48 MB and its proot 2 MB. Neither had used a measurable second of
  CPU.

**The pick is dinit.**
- Its service files map onto home-manager's units: `type` process or scripted, `command`,
  `depends-on` / `waits-for`, `restart`, `logfile`, environment files.
- It is a twentieth of process-compose's memory.
- `dinitctl` gives start, stop and status.

Next is the neusis option that translates the allowed `systemd.user.services` into dinit
services, with the launcher starting `dinit -u` at login when its socket does not answer.
