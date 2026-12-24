---
id: RUN-20261224-fmgxdz
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261224-fmgs09
asks: "Against an sshd that lets one key read one repository: do the follower's fetches, a build from a shallow fetch and the switch check work with that key alone?"                # what was tried; with found:, its line in lists
found: "Yes, all of them: the home from a shallow fetch is the same derivation as from a full clone, a commit never pushed is refused, and the key cannot write"               # what it showed
protocols: []
status: done           # planned | in_progress | done | aborted
created: 2026-12-24
author: agent:claude-neusis-cleanup-rebelfleet
script: notes/runs/RUN-20261224-fmgxdz/run.sh           # executable that re-creates this run, relative to the repo root
commit: 444fe3b2aa097b81176559102843fae5a60e7ee1
host: rogue
outputs:
  - path: notes/runs/RUN-20261224-fmgxdz/loopback.log
    sha256: 2e82fa0d4a9871d30ebd3a12fca8cc044075efd2d1e399dd1e8fb7376bdc6737
---

## Notes
Output in `loopback.log`. The repository was rebelfleet as built that day (7 commits), served on
loopback, so the times say nothing of GitHub; the same fetch of neusis's 1627 commits from GitHub
over https took 0.6 s and 868 KiB.

comin itself is not in this run but in `vm-auto-update`, whose repository is behind such a key since
ebd4901. There it first failed: comin logs in as `comin`, its `auth.username`, and not as the user in
the url, so the module sets the user. The three sparks tried (lgspark1, 4 and 5) build from a shallow
bare repository with their own nix.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [x] against an sshd of the run's own
- [ ] against GitHub, with a deploy key of rebelfleet's (a run of its own)
