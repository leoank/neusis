---
id: RUN-20261207-mpmvrz
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261207-mpedww
protocols: []
status: done
created: 2026-12-07
author: agent:claude
script: notes/runs/RUN-20261207-mpmvrz/run.sh
commit: 47f51b40327fb0d9e41873f45a63e18ab91797a3
host: rogue
env:
  HOST: ghost001
outputs:
  - path: notes/runs/RUN-20261207-mpmvrz/summary.txt
    sha256: e7214f8d93374bf35d41f9aa5a07d561afbb5aeed0af04ee32202dcd01534aca
  - path: notes/runs/RUN-20261207-mpmvrz/run.log
    sha256: 8ec33a7432a5006663b48ce8195ee52b9aad84594b23ba3002e312db953503d2
asks: 'probe on /srv at rest, with a build writing 4 GiB in /srv/nix-build, and with the same write on the root disk: synced writes 4 ms at rest, 3.4 s median and 8.8 s max under the /srv build (21 hub slow statements), 4 ms with the load on root'
found: null
---

## Notes
Ran from rogue against ghost001 on 2026-12-07 ~19:00 UTC (`run.sh`; raw outputs in `out/`,
summary in `summary.txt`). Synced 4 KiB writes on `/srv` (sdc), in ms, inside the load's window:

| case | load | p50 | p99 | max | writes > 1 s | load MB/s | hub slow statements |
|---|---|---|---|---|---|---|---|
| A | none | 4.0 | 5.5 | 145.8 | 0 | - | 0 |
| B | 4 GiB written in `/srv/nix-build` by a build | 3379 | 8844 | 8844 | 20 of 26 | 49.7 | 21 |
| C | 4 GiB written by `dd` on the root disk | 4.0 | 7.4 | 8.6 | 0 | 49.7 | 0 |

- Both volumes take a 4 GiB burst at the Balanced tier's ~50 MB/s cap; the write lands in the
  page cache in seconds and drains for ~80 s, and the disk's queue then holds every synced write
  behind it: sdc averaged 2.5 s per write in B (1.2 ms at rest), sda 2.3 s in C.
- Under B the probe managed 26 writes in the window against 168 in C, and the live hub logged 21
  slow statements; in C, /srv was as at rest. The instance's shared network path to its volumes
  is not the bottleneck at this load; each volume's own cap is.
- C shows the same stall moves to the root disk with the builds: synced writes there (the nix
  store's database, journald, comin's git) will wait during a large build instead of the hub's.
- Not controlled: other traffic on ghost001 (the hub's own writes, VictoriaMetrics, nothing else
  building) and OCI's volume performance at the time. A first attempt (`out-attempt1/`,
  `run.log-attempt1`) had A and B (p50 4.0 ms; B p50 2867 ms, max 7416 ms, hub 45 slow
  statements) but no C: `dd of=~/…` does not expand the tilde, fixed to `$HOME` before this run.
  A smoke test of `load.nix` before it confirmed both jobs build on ghost001 and write on sdc.
- The run itself made the hub slow for ~2 minutes twice (cases B), as expected.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [x] A, B and C in one run, summary and raw outputs in the run directory
