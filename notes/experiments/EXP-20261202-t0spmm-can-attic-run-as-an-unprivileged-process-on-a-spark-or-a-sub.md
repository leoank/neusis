---
id: EXP-20261202-t0spmm
type: experiment
schema_version: 1
title: Can attic run as an unprivileged process on a spark (or a submit host), serve the sparks and SLURM jobs, skip paths the public caches hold, and keep our own signatures?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-rabxdn, EXP-20261202-sq8s2g]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
Ank asked (2026-12-02) what attic buys over the Ceph file cache (ADR-0025) and to try running it
on a spark first, else on one of hex/hal/max, within Scientific Computing's policy (no rule
against a user process serving a port; fair use on hex/hal is 8 cores; see
[[EXP-20261202-sq8s2g]]). Attic's claimed advantages answer the file cache's weak points from
[[EXP-20261202-rabxdn]]: it skips paths the upstream caches sign (a file cache must hold whole
closures), deduplicates chunks, and garbage-collects by retention. Does it work here, without
root, for the sparks and for SLURM jobs? And does it serve our own signatures next to its own,
the open question R8 of ADR-0014 (attic on spirit)?

## Hypothesis and predictions
H1 (runs): `atticd --mode monolithic`, shipped as a bundle with its glibc (no /nix needed),
SQLite and local storage on a spark's `/ssd`, runs as kumar on an unprivileged port, and keeps
running after the ssh session that started it ends (Linger=no, but logind does not kill
`setsid` processes by default on Ubuntu).
H2 (upstream filter): with `cache.nixos.org-1` and `cache.nixos-cuda.org` as the cache's
upstream key names, `attic push` of hello-lab's closure uploads only hello-lab, and of the
PyTorch env from [[EXP-20261202-paxkzz]] (lgspark4) only the two locally built env paths, not
the ~134 CUDA paths; a consumer gets the rest from the public caches.
H3 (consumers): another spark (proot) and a SLURM job on a node (nix-user-chroot) fetch from it
as an HTTP substituter, with nothing built; a job can also push (the attic client inside
nix-user-chroot). If the nodes cannot reach a spark's port, the server belongs on a submit host.
H4 (signatures): a path signed with `lmb-cache-1` before `attic push` is served with that
signature next to attic's own; if not, consumers must trust attic's key (R8 of ADR-0014).
H5 (speed): a 256 MB lab path is fetched at a rate near what the network test measured for that
pair of hosts, not limited by proot or attic.

## Plan
`notes/runs/RUN-20261202-t0tjy4/run.sh` from rogue. Server on the spark with the better network
in [[EXP-20261202-sq8s2g]] (lgspark5 unless the run says otherwise), at
`/ssd/kumar/attic/{bin,lib,storage,server.db}`, port 8399, an RS256 token secret in a 0600 file
on that `/ssd`; the admin token in `~/.config/attic/` (0600, shared home). One cache `lmb`,
public-read, upstream key names `cache.nixos.org-1` and `cache.nixos-cuda.org`. The client is
nixpkgs' attic-client run inside proot (sparks) or nix-user-chroot (jobs). Pushes: hello-lab
(salted, `lab/`) from the server spark, the torch env from lgspark4, a 256 MB lab path, a
pre-signed lab path; x86_64 hello-lab from a SLURM job. Fetches: lgspark1 (hello-lab, the big
path), a second SLURM job on another node (x86_64 hello-lab). atticd is stopped at the end; its
storage stays until Ank decides.

## Success criteria
H1-H3 hold: attic is a working alternative to the Ceph file cache on lab hardware, and Ank
chooses between them with H2's and H5's numbers. H4 settles R8 of ADR-0014 either way.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-t0tjy4]] attic on a spark: pushes from sparks and a SLURM job, fetches on another spark and a node, upstream filtering, signatures, speed: works without root for sparks and jobs and skips upstream paths; drops our signatures; serves ~20 MB/s per path (attempts 2-4 measured why)

## Conclusion
Draft (agent, 2026-12-03), for Ank to approve. Attic runs on a spark without root and does the
two things a file cache cannot, but it is not faster, and it costs a process to keep alive.

H1 holds: atticd, shipped as a native bundle with its glibc (no proot), ran as kumar on port
8399 with SQLite and storage on lgspark5's `/ssd`, and outlived the ssh session that started it
(Ubuntu's logind does not kill detached processes). It used 62-211 MB of memory and 17 s of CPU
over the whole run. It will not survive a reboot unless a user crontab `@reboot` entry restarts
it (crontabs are allowed, [[EXP-20261202-sq8s2g]]).

H2 holds, and this is attic's main gain: pushing hello-lab uploaded 1 path and skipped 4 as
upstream; pushing the PyTorch env uploaded 1 path and skipped 116 CUDA paths that
cache.nixos-cuda.org serves. The file cache would have taken all 117 (several GB). The other
side of it: consumers still fetch those paths from the public caches, whose speed is a lottery
([[EXP-20261202-sq8s2g]]); removing the upstream key names makes attic mirror them instead.

H3 holds: lgspark1 (proot) and a SLURM node (nix-user-chroot) fetched from it with nothing
built, and a job pushed to it; the x86_64 push even deduplicated 15% against the aarch64 one.

H4 is false: attic replaced our `lmb-cache-1` signature with its own (`lmb:…`). Consumers must
trust attic's key, so whoever runs the server is in the trust base. This answers R8 of
ADR-0014 (attic on spirit) the same way.

H5 is false: a chunked NAR is served at about 20 MB/s per download whatever the chunk size
(64 KiB or 1 MiB) or compression (zstd or none), from the server itself as from other hosts;
only an unchunked NAR goes faster (27-150 MB/s, uneven). The limit is in attic's chunked serving
path, not the network (9 Gbit/s) or the disk. Nix fetches several paths in parallel, so a
closure of many paths should do better in aggregate (not measured); one large path (a 1 GB cudnn)
would take about 50 s. For comparison, the Ceph file cache's single stream was 30-50 MB/s.

For the choice (Ank's): attic saves Ceph space and does its own GC, at the price of a process on a
spark to keep running and restart, our signatures traded for attic's key, and about the same
speed as Ceph. The file cache needs nothing running and mirrors upstream paths (sparing consumers
the download lottery) but must hold whole closures and needs the prune script.
