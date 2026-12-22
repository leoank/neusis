---
id: RUN-20261202-gzgcdc
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261202-gzgcaw
protocols: []
status: planned           # planned | in_progress | done | aborted
created: 2026-12-02
author: agent:claude
script: notes/runs/RUN-20261202-gzgcdc/run.sh
asks: 'the deskflow service on rogue and curiosity after deploying: state, log, TLS, a runtime switch (planned)'
found: null
---

## Notes
Planned: after curiosity's install. The script reports; the grants, prompts and pointer
moves are by hand (checklist).

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [ ] Deskflow GUI quit on rogue and out of its login items
- [ ] curiosity's fingerprint in users/ank/services/deskflow.nix, rogue redeployed
- [ ] rogue: Accessibility granted (to Deskflow.app, or deskflow-core itself), service serving
- [ ] curiosity: GNOME's remote-interaction prompt answered, client connected
- [ ] pointer, keyboard and clipboard across
- [ ] `run.sh switch` on rogue; a rebuild keeps the picked layout
