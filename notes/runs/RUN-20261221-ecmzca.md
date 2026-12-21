---
id: RUN-20261221-ecmzca
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261221-dh6e6d
asks: "with all three Istore nodes routed through bbaum-pc-5, does science-data-home mount from rogue every time"  # what was tried; with found:, its line in lists
found: "yes: istore routed and open; science-data-home mounted and wrote on three tries, and its folder is /istore/kumar on hex"  # what it showed
protocols: []
status: done                # planned | in_progress | done | aborted
created: 2026-12-21
author: agent:claude
script: notes/runs/RUN-20261221-ecmzca/run.sh           # executable that re-creates this run, relative to the repo root
commit: 3da4f60f43b8dde735560c4b16d51326c4f86cfc
host: rogue
env:
  SMBUSER: kumar
outputs:
  - path: notes/runs/RUN-20261221-ecmzca/mount-20261221-130626.txt
    sha256: ca0678eeeffc2fa626c990b0e90f2ab5410653e523044ff2c40e0a3797b9497c
  - path: notes/runs/RUN-20261221-ecmzca/mount-20261221-130648.txt
    sha256: ca0678eeeffc2fa626c990b0e90f2ab5410653e523044ff2c40e0a3797b9497c
  - path: notes/runs/RUN-20261221-ecmzca/mount-20261221-130704.txt
    sha256: ca0678eeeffc2fa626c990b0e90f2ab5410653e523044ff2c40e0a3797b9497c
  - path: notes/runs/RUN-20261221-ecmzca/reach-20261221-130626.txt
    sha256: 6756ccc3f5dab45ac7bb3b1f89fc0df1fb5ab0538a256d45540b377eb86a2454
---

## Notes
Same script as RUN-20261221-dzptv4. Before it, Ank asked for all three Istore nodes to be
routed (2026-12-21): the other two `/32`s added on bbaum-pc-5 and synced (19 routes).
`reach`: istore routed and open. `mount` three times (DNS cache flushed where allowed):
`science-data-home` mounted and wrote each time; hex then showed `/istore/kumar`, created by
the first login.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [x] reach, mount x3 
