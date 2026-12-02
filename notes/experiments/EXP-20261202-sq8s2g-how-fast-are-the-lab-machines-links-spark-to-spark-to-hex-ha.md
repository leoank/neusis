---
id: EXP-20261202-sq8s2g
type: experiment
schema_version: 1
title: How fast are the lab machines' links (spark to spark, to hex/hal/max and cluster nodes, to the public caches, to Ceph), and can a spark serve a port the others reach?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
review: pending
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-rabxdn, EXP-20261202-paxkzz]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
Ank asked (2026-12-02) whether a cache server (attic) could run on a spark, or else on one of
hex/hal/max, and expects the machines to be on a fast network. Before placing a service, measure
what the links give and whether a spark can serve at all: the link speed of each host, TCP
throughput between sparks and from the submit hosts and a cluster node to a spark, download
speed from cache.nixos.org and cache.nixos-cuda.org (one CUDA fetch took two hours on lgspark4,
[[EXP-20261202-paxkzz]]), Ceph throughput (the Ceph cache of ADR-0025), and what keeps a user
process running on a spark (lingering, cron).

Policy, read 2026-12-02 on the Scientific Computing pages (computer-cluster, data-storage,
using-linux-at-the-lmb, storage-best-practices, unix-software): nothing forbids a user process
that listens on a port. hex and hal are shared interactive servers with a fair-use limit of 8
cores (max: 24) and a warning about memory; the cluster forbids ssh to nodes without a job;
`/cephfs` is "very full" and data should go to `/cephfs2`. The sparks are `lg` workstations, not
listed under any limit. Scientific Computing itself runs RStudio Server on hex and hal.

## Hypothesis and predictions
H1: the sparks' 10 GbE links (seen on lgspark4: `enP7s7`, 10000 Mb/s; hex: 100 GbE) give
spark-to-spark and hex-to-spark TCP throughput of at least 5 Gbit/s; if far less, a shared
switch or the path limits it, and a server's placement matters less than its cache hit rate.
H2: a spark accepts connections on an unprivileged port from the other sparks, the submit hosts
and a cluster node (no host firewall in the way). If false, a server on a spark serves only
itself and attic would have to run on a submit host.
H3: downloads from the public caches run at tens of MB/s or more; the two-hour CUDA fetch was
an outlier. If they are slow everywhere, a lab cache saves real time.
H4: Ceph (`/cephfs2`) reads and writes large files at hundreds of MB/s from a spark and from hex.
H5: user processes on a spark end with the last session (Linger=no) and user crontabs are
allowed, so a server can be (re)started by `@reboot` cron without root.

## Plan
`notes/runs/RUN-20261202-sq9s5x/run.sh` from rogue. Static `iperf3` for aarch64 and x86_64
(`bins/flake.nix`) copied to each spark's `/ssd` and to `/cephfs/kumar/nix-tools`. Per host
(lgspark1, lgspark4, lgspark5, hex, hal, max, and one cpu node in a 10-minute job): link speeds;
`iperf3 -c lgspark4 -P 4 -t 10`, forward and reverse, against an iperf3 server on lgspark4
(port 5201); 262 MB from cache.nixos.org (ghc's NAR) and up to 1 GB from cache.nixos-cuda.org
(cudnn's NAR), 60 s cap each; on lgspark4 and hex a 4 GiB direct-I/O write and read on
`/cephfs2/kumar`. On the sparks: `loginctl` lingering and `crontab -l`. Nothing is installed or
enabled; the iperf3 server stops at the end.

## Success criteria
Numbers for every link, and H2 answered: they place attic (spark or submit host) for the next
experiment, and tell whether the Ceph cache should move to `/cephfs2`.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-sq9s5x]] link speeds, iperf3 to lgspark4 from sparks, submit hosts and a cluster node, public cache downloads, Ceph throughput (planned)

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
