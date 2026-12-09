---
id: EXP-20261209-jygrnc
type: experiment
schema_version: 1
title: Can a cron job on a spark, outside any login, keep the proot home's services and their secrets up after a reboot, and switch the home to a new commit like comin?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-09
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
A spark home's services (saarthi-node, saarthi-shells) run under dinit, which the launcher
starts at the next interactive login (ADR-0028, EXP-20261207-k9yf4e). Two gaps:
- **After a reboot** nothing runs until someone logs in. There is no systemd linger, and no
  root.
- **Secrets** are mounted by agenix into `$XDG_RUNTIME_DIR/agenix`, which is
  `/run/user/<uid>`. logind removes that directory when kumar's last session on the spark ends
  (no linger), and `RemoveIPC` is on, so `/dev/shm` is no refuge either. A service started
  without a login would find no secrets. Today the directory survives only because dinit keeps
  its login session "closing".
- **A changed secret** reaches a running service only by a manual `neusis-services restart`.

Ank wants something like comin on the sparks. The proposal is a per-spark cron job of kumar's
(the crontab is per machine; there is no cron.allow or cron.deny):
- each tick, start the home's services if they are not running, with the secrets mounted;
- when the followed branch has a new commit, `launcher switch` to it;
- restart the services when the switch changed their secrets.

The secrets move to `/ssd/kumar/.neusis` (0700), beside the age identity that already decrypts
them, so plaintext there adds no exposure the key does not already give.

Is cron a sound base for that?

## Hypothesis and predictions
- **H1: cron runs the launcher.** A job in kumar's crontab on lgspark4 runs outside any logind
  session, without `XDG_RUNTIME_DIR`. The NFS home is readable (it is mounted `sec=sys`, not
  Kerberos), and `launcher -c` runs nix in proot. If false, the job fails to start, cannot
  read the home, or proot fails without a session.
- **H2: a tick brings the services back.** With dinit stopped (standing in for a reboot), a
  cron tick running `launcher services` with `XDG_RUNTIME_DIR` set to a directory on `/ssd`
  mounts the secrets there and starts dinit. saarthi-node then runs and reconnects, and keeps
  running after the cron job exits. If false, dinit dies with the job, or the node cannot read
  its token.
- **H3: a switch runs from cron.** `launcher switch github:leoank/neusis/<rev>` from a cron
  tick fetches the flake from GitHub and activates. If false, cron's environment lacks
  something the fetch needs, such as a proxy, certificates or PATH.

## Plan
On lgspark4, which only Ank and agents use:
1. Put a prototype tick at `/ssd/kumar/.neusis/bin/tick-exp`. It logs its environment to
   `/ssd/kumar/.neusis/log/tick-exp.log` and does what `/ssd/kumar/.neusis/tick-exp.mode`
   says: `probe` (H1), `services` (H2) or `switch <rev>` (H3).
2. Back up kumar's crontab (none today), then add one line running the tick every minute.
3. H1: mode `probe`; wait for a tick.
4. H2: mode `services`; shut dinit down with `neusis-services shutdown`, and wait for a tick to
   start it. Check that dinit and saarthi-node are running, that the token file is under
   `/ssd`, and the node's log.
5. H3: mode `switch` with the current main.
6. Clean up: remove the cron line and the tick, then restart dinit through a normal
   `launcher services`, so the node uses `/run/user` again as before. Keep the logs.

## Success criteria
- H1: a tick's log shows no `XDG_RUNTIME_DIR` and `launcher -c` exits 0 with nix's version.
- H2: within two minutes of the shutdown, dinit and saarthi-node run again, started by cron,
  with the secrets under `/ssd`. The node's log shows it connected after the restart, and the
  process is still alive a minute after the tick.
- H3: the switch exits 0 within cron, and the home's generation is the one built from the rev.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261209-jyxab7]] cron ticks on lgspark4. H1 and H2 hold: the launcher runs from
  cron without a session, and a tick restarted dinit and saarthi-node (registered in 2 s) with
  the secrets on `/ssd`. H3 failed in activation only because cron sets no `USER`; with it
  exported (`followup.sh`), a switch to a GitHub rev from cron took 22 s.
- [[RUN-20261209-kgmwa7]] the built version on lgspark4: the switch installed the cron line
  and mounted the secrets on `/ssd`; a stopped dinit came back within 33 s with no login; the
  tick's signature check passes canary's signed head and fails an unsigned commit; ticks with
  nothing to do log nothing.
- [[RUN-20261209-kgmwa7]] compute run, not yet described

## Conclusion
*Draft by agent:claude, 2026-12-09, for Ank's review.*

**Positive: kumar's crontab is a sound base for keeping a spark's home running and updated.**
- Cron runs kumar's jobs on the spark outside any login. The NFS home is readable
  (`sec=sys`), and proot and nix work with cron's bare environment.
- A tick that finds dinit down mounts the secrets and starts it, and the services outlive the
  job. With the secrets on `/ssd` they no longer depend on `/run/user`, which logind removes
  when kumar's last session ends.
- A switch from cron fetches from GitHub and activates, once the launcher sets `USER`.

**What this supports building:**
- each spark's secrets on `/ssd/kumar/.neusis` (`age.secretsDir`);
- the launcher setting `USER` when it is missing;
- `launcher tick`: run by cron, it starts the services if they are down and, when the
  followed branch moved, switches to it;
- restarting the services when a switch changed their secrets.

**Built and checked** ([[RUN-20261209-kgmwa7]]): all four, on lgspark4. The update itself
(a switch triggered by canary moving) is first exercised when canary carries this change.

**Not tested:** an actual reboot (cron's `@reboot` or the first tick after one); the tick
stands in for it by finding dinit stopped.
