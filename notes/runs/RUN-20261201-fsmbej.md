---
id: RUN-20261201-fsmbej
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261201-fsf3ac
protocols: []
status: planned           # planned | in_progress | done | aborted
created: 2026-12-01
author: agent:claude
script: notes/runs/RUN-20261201-fsmbej/run.sh
---

## Notes
Planned, not run yet: deferred to the installed system (Ank, 2026-12-01), before step 6 of
docs/curiosity-install.md; it needs root, so Ank runs it. Copy the script to
curiosity (it has no neusis checkout), then `run.sh enroll` once, `run.sh pcrs` after a Windows
boot and again after a plain reboot. The readings and logs go to SPARKDATA under
`runs/RUN-20261201-fsmbej/`. Not under the script's control: the firmware's TPM state and
whatever Windows measures or changes between the readings.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [ ] `run.sh enroll` on the installed curiosity
- [ ] Windows boot, then `run.sh pcrs`
- [ ] plain reboot, then `run.sh pcrs`
