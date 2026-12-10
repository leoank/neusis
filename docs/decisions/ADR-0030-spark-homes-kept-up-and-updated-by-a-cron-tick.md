# ADR-0030: The spark homes are kept up and updated by a cron tick that follows deploy/canary, signed

Status: proposed (the choices are Ank's, 2026-12-09; this text awaits their review)
Date: 2026-12-10
Extends: ADR-0028 (the spark homes behind a swapped `$HOME`); nothing in it is superseded.

## Context
Under ADR-0028 a spark home's services (saarthi's node and shell holder) run under dinit, which
the launcher starts at the next interactive login. That left three gaps:
- **After a reboot** nothing ran until someone logged in. A spark has no root, no systemd user
  manager that starts by hand, and no linger (EXP-20261207-k9yf4e).
- **The secrets** were in agenix's default `$XDG_RUNTIME_DIR/agenix`, i.e. `/run/user/<uid>`.
  logind removes that directory when kumar's last session on the spark ends, and a process
  started without a session has none. `/dev/shm` is no alternative, because `RemoveIPC` empties
  it at the same moment.
- **Updates and rotated secrets** needed a manual `launcher switch` on each spark, and a
  rotated secret also needed a manual `neusis-services restart`.

The rest of the fleet updates itself with comin, which follows a deploy branch and switches only
to heads signed by an anklab signer. comin needs root and systemd.

Ank asked for something like comin on the sparks. They follow `deploy/canary` (rogue's group)
with signatures checked, with a tick every minute.

Alternatives considered:
- `@reboot` alone: it covers a reboot but not a dinit that dies, and it does not update.
- A dinit service doing the updates: a switch from inside the swap cannot restart dinit, which
  would end up under that shell's proot.
- Following `main` unchecked: it is faster, but a broken or forged commit would reach the sparks
  ungated.

## Decision
- **Cron.** Each spark's crontab (per machine; kumar is allowed cron) runs
  `~/.neusis/hosts/<spark>/bin/launcher tick` (`neusis.proot-home.tick.schedule`, every
  minute). The launcher keeps that one line, marked `# neusis-tick`, and leaves the rest of the
  crontab alone. EXP-20261209-jygrnc showed that cron runs the launcher outside any session,
  with the NFS home readable (`sec=sys`). The launcher now sets `USER`, which cron leaves unset
  and home-manager's activate needs.
- **The tick**, under `flock`:
  - with `autoUpdate.branch` set, it switches to the branch's new head if
    `git verify-commit` passes against `registry.signers.anklab`, as comin checks;
  - it then mounts missing secrets and starts dinit if it is down, or restarts it if the
    services or their secrets changed.

  Each head is tried once; a failed switch is tried again after an hour, and a manual switch
  stays until the branch moves. dinit is started with the lock's descriptor closed (f703a4f).
- **Secrets on the spark's disk:** `/ssd/kumar/.neusis/agenix` (`age.secretsDir`), beside the
  age key that already decrypts them, so plaintext there adds no exposure the key does not.
- **Restart on secret change:** dinit's recorded state includes agenix's mount-script path,
  which changes with any secret, so a switch that changed a secret restarts the services.

## Consequences
- After a reboot, or when dinit dies, the services are back within a minute without a login.
  An actual reboot has not happened yet; the tick was tested against a stopped dinit.
- The sparks get each canary commit within a minute or two. CI does not build their homes,
  so a commit that breaks only a spark home promotes anyway. It fails in that spark's tick
  (logged in `/ssd/kumar/.neusis/log/tick.log`), and the spark stays on its last home. Unlike
  comin there is no email.
- Every switch pushes the generation to the lab cache (EXP-20261209-ep4v62), so the second and
  third sparks on a commit fetch what the first built.
- A rotated secret reaches the services by commit and push alone.
- A new spark, or one on a launcher without the tick, needs one switch by hand; that switch
  writes the cron line.
- A machine without cron would need another trigger; the option stays null there.
