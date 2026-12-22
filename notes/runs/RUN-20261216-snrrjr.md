---
id: RUN-20261216-snrrjr
type: run
schema_version: 1
kind: compute               # bench | compute | assembly | calibration
project: PRJ-0001
experiment: EXP-20261216-sk2qgz
protocols: []
status: done              # planned | in_progress | done | aborted
created: 2026-12-16
author: agent:claude
commit: bc66af7            # the run's files were uncommitted; test.nix pins its nixpkgs, attic.patch the lab change
script: notes/runs/RUN-20261216-snrrjr/run.sh           # executable that re-creates this run, relative to the repo root
asks: 'the lab''s spirit with the change, and a 3-node VM on its nixpkgs: evaluates, config-checks, pushes and substitutes with only the cache key'
found: H1 and H2 hold
---

## Notes
Lab repo: carpenter-shen-lab/neusis main at ea49d15 with `attic.patch` (the PR's change:
`machines/spirit/attic.nix`, its import, and 8080 in spirit's forced `tailscale0` ports).
Builds on oppy (`STORE=ssh-ng://ank@oppy`). Three runs; the first two failed in the harness:

| Run | Log | What happened |
|---|---|---|
| 1 | run-1.log.gz | H1 held; H2 stopped at reading the cache key: `attic cache info` writes to stderr. The config had a test-only secret then |
| 2 | run-2.log.gz | `attic.nix` now makes its own secret (`atticd-secret`, below); the probe build failed: its builder was a plain string, outside the client's sandbox |
| 3 | run.log.gz | client sandbox off; every check below |

H1, the lab's spirit with the change:

| | |
|---|---|
| `tailscale0` TCP ports | 80, 8080, 22000 (before: 80, 22000); no other interface; global TCP still only 22 |
| atticd | enabled, `[::]:8080`, env `/var/lib/secrets/atticd.env`, no failed assertions |
| `unit-atticd.service` (runs `atticd --mode check-config` on the config) | built |

H2, the VM (nixpkgs a32edd7; cache with the PR's `attic.nix` behind a firewall built like the
lab's, eth1 for tailscale0; client; consumer):

| Check | Result |
|---|---|
| atticd active | yes |
| secret made on the machine | `/var/lib/secrets` 700 root, `atticd.env` 600 root; the same after restarting both units |
| 8080 only on eth1 in nftables | yes |
| owner token (from `atticd-atticadm`), from the client: create `neusis`, make it public | yes; key `neusis:…` |
| CI token (pull, push): push a two-path closure | both paths uploaded |
| CI token: create a cache | refused (AccessError) |
| consumer, no token, only `neusis:` trusted: `nix-store -r` | the closure, both paths; signed `neusis:` |
| consumer with another key trusted | refused |
| restart: owner token still valid, data kept | yes; `/var/lib/private/atticd` holds server.db and storage |

Not covered: the tailnet ACL (rogue reached spirit's open port 80 and not a closed one, so the
host firewall is the gate), a real CI node, throughput (20 MB/s per chunked NAR,
[[EXP-20261202-t0spmm]]). On spirit (checked 2026-12-16): `/` has 1.6 TB free;
`/var/lib/secrets` does not exist; nothing listens on 8080.

## Reproduce
Run `script` from the repo root in the project's dev shell at `commit`; it must produce the
same outputs. Note here what it cannot control.

## Checklist
- [x] H1 and H2 on the lab's nixpkgs 
