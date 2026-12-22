---
id: RUN-20261202-jxehjd
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261202-jvnbjz
protocols: []
status: done              # planned | in_progress | done | aborted
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
script: notes/runs/RUN-20261202-jxehjd/run.sh
commit: dc5e78a3ed3fb99f7cb19efba2c98b9c8c6dbb7c
host: rogue
outputs:
  - path: notes/runs/RUN-20261202-jxehjd/out/results.tsv
    sha256: 6c4aee6e648abdb41f80d0a7c41b91b257b5022bd27653f58c0474330c978821
  - path: notes/runs/RUN-20261202-jxehjd/out/termux.file-magic.log
    sha256: 8b85ea9e81bbf038811ac46c52aede872f5db2d63199cea25ac860f7497242a2
  - path: notes/runs/RUN-20261202-jxehjd/out/termux.hello-rebuild.log
    sha256: 18a8c68031b999a2ce1b3f8f7b7ebfdb4d0b87cdbc745ca7b921a13b4a45d434
  - path: notes/runs/RUN-20261202-jxehjd/out/termux.hello.log
    sha256: f794733e8319ec0a0e48a31b24611448939064fed162c8a290675d53fc0d5d1e
  - path: notes/runs/RUN-20261202-jxehjd/out/termux.hm-build.log
    sha256: 877c0cff4ef20d3c07d53a5580ab868ac410d36ff612b9e88edc9cff296754c4
  - path: notes/runs/RUN-20261202-jxehjd/out/termux.pydev.log
    sha256: db030319072eca389d5f7abbcfbac7581537e22d0bdec907e765a6f5d6cc06b9
  - path: notes/runs/RUN-20261202-jxehjd/out/termux.test-x.log
    sha256: d5e3ee7a954a046028a6685868f3cc842b420f184bfa13ae823c241696f9f0b7
  - path: notes/runs/RUN-20261202-jxehjd/out/termux.version.log
    sha256: 7b555765c29c3cd917d506fe08cc506d7b1e8129c4130c97b317c3907649a3a0
asks: 'four proot variants with fresh stores on `/ssd`: upstream 5.4.0 (with or without seccomp) and 5.5.0 fail `test -x`, the dev shell, home-manager and a rebuild'
found: the termux fork passes all six
---

## Notes
Driven from rogue; `remote.sh` ran on lgspark1 (as `kumar`, detached) at dc5e78a, about
17:50-18:20 on 2026-12-02. Each variant had a fresh store in `/ssd/kumar/proot-exp/store-<v>`,
bound to `/nix`; static nix 2.35.6; substituter cache.nixos.org only.

| variant | hello | test-x | file-magic | pydev | hm-build | hello-rebuild | store |
|---|---|---|---|---|---|---|---|
| Alpine 5.4.0 | ok 48 s | fail | ok | fail | fail | fail | 2.3 G |
| 5.4.0, `PROOT_NO_SECCOMP=1` | ok 13 s | fail | ok | fail | fail | fail | 2.3 G |
| 5.5.0 | ok 21 s | fail | ok | fail | fail | fail | 2.4 G |
| termux `c0b2d09` (reports 5.1.0) | ok 6 s | **ok** | ok | **ok** 306 s | **ok** 20 s | **ok** 28 s | 2.6 G |

All upstream failures are one bug: `test -x` is false for a `-r-xr-xr-x` file, so
`makeWrapper` aborts (`Cannot wrap …/python3.14 because it is not an executable file`, which
fails `hm-build`), Python's env comes up without its site-packages (`No module named
'numpy'`), and hello's `configure` gives up (`abort-due-to-no-makefile`). Under termux the
dev shell imports numpy 2.5.3, the home-manager generation builds, and hello rebuilds from
source. Times include downloading; `hm-build` ran after `pydev` in the same store and shares
much of its closure.

Earlier attempts, kept in `attempt2-out/`: the first ran nothing (a shell function under
`timeout`), the second failed because nix 2.35 silently fell back to a chroot store in
`~/.local/share/nix/root` on NFS (987 MB, removed) and because patchelf had broken the
bundled ld.so. Not controlled by the script: network speed to cache.nixos.org, Alpine edge
(the apk URL changes when `-r2` is superseded).

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [x] four variants, six tests each, on lgspark1
- [ ] the same on lgspark4/5 
