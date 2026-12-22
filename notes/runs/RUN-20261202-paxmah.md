---
id: RUN-20261202-paxmah
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261202-paxk6w
protocols: []
status: done                 # planned | in_progress | done | aborted
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
script: notes/runs/RUN-20261202-paxmah/run.sh
commit: 3a3d9f0b46ec306148b6fbe0d28a0763f48a154d
host: rogue
outputs:
  - path: notes/runs/RUN-20261202-paxmah/out/attempt-1/lgspark4.tsv
    sha256: 6ff28e2d73bc350e0859f89abe18a6c3367db2506e42d3051472d6cdd6ac33a8
  - path: notes/runs/RUN-20261202-paxmah/out/attempt-1/lgspark5.tsv
    sha256: d1841005944f6fb644e3c0d372e06a94649841be4a6bcc712fe3a67aecf809f6
  - path: notes/runs/RUN-20261202-paxmah/out/lgspark4.tsv
    sha256: d503b16c5f36f5559dc3b0f93c31d4551f3d401b440c59188ad97d17ab51d2a4
  - path: notes/runs/RUN-20261202-paxmah/out/lgspark5.tsv
    sha256: 620c7ec1925284ac3246dee1b3f5c19f740ccb40e5a7c9d09b8b7c6c74eba1da
asks: lgspark4 builds under proot
found: 'lgspark5 fetches from a signed cache on Ceph, and receives a second build over ssh: both routes work (ssh after two script fixes: daemon-trust-override, signing)'
---

## Notes
2026-12-02, lgspark4 builds, lgspark5 receives; both in proot-termux over their own `/ssd` stores.

| route | step | result | seconds |
|---|---|---|---|
| Ceph | build `via-ceph` from source on lgspark4 | ok | 28 |
| Ceph | `nix copy` into `file:///cephfs/kumar/nix-cache` (zstd, signed `spark-cache-1`) | ok | 0 |
| Ceph | cache size after: the path and its runtime closure not already on cache.nixos.org | 11 MB, 11 files | |
| Ceph | lgspark5 dry run | 0 to build, 1 path to fetch (74.8 KiB) | |
| Ceph | lgspark5 fetch, run, `path-info --sigs` | ok, signed `spark-cache-1` | 1 |
| ssh | build `via-ssh` on lgspark4 | ok | 28 |
| ssh | `nix store sign -r` with the spark key | ok, 5 signatures | 0 |
| ssh | `nix copy --to ssh-ng://lgspark5?remote-program=<proot nix daemon --stdio>` | ok | 1 |
| ssh | lgspark5: path valid, signed `spark-cache-1`, runs | ok | 0 |

The Ceph route passed on the first attempt; the ssh route needed three (`out/attempt-1/` holds
the first attempt's full output, Ceph included; `out/attempt-2/`; the final ssh steps in `out/`):
1. `nix daemon --force-trusted` refused to start: it needs the experimental feature
   `daemon-trust-override` in the receiving wrapper.
2. Connected, but lgspark5 refused the path as unsigned (`require-sigs` holds even for a
   trusted client). Fixed the realistic way: the builder signs with the spark key and the
   receiving wrapper trusts it, as the Ceph route does.
3. Passed.
The sparks reach each other by ssh with rogue's agent forwarded (`ssh -A`); lgspark5's host key
was accepted on first use into the shared `known_hosts`. The dry-run tally in `lgspark5.tsv` is
empty only because its pattern expected the plural "these N paths"; the log says "this path
will be fetched". `built on` prints no host: `hostname` is not in the build's PATH, so the
signature is the provenance.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [x] Ceph file cache and ssh copy between sparks
