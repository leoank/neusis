---
id: EXP-20261221-dh6e6d
type: experiment
schema_version: 1
title: Can rogue reach the lab's Istore, teraraid and cephfs2 SMB shares through its tailnet route, and under which share names, so smb-mount can mount them on demand like lmb-cephfs?
asks: Can rogue reach the lab's Istore, teraraid and cephfs2 SMB shares through its tailnet route, and under which share names, so smb-mount can mount them on demand like lmb-cephfs?                # what it asks; with found:, its line in lists
found: "cephfs2, teraraid3 and Istore all mount on demand from rogue: cephfs2 was already routed, nfs1 needed one /32 and Istore three (its name rotates over three nodes)"  # what came of it, written when it is concluded
project: PRJ-0001
review: approved
approval: {by: ank, on: 2026-12-23}
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-mvs0hr]
created: 2026-12-21
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
Ank wants the lab's Istore, teraraid and cephfs2 on rogue beside the Ceph share it already
mounts on demand (`smb-lmb-cephfs`, [[EXP-20261202-mvs0hr]]), declared through the
`smb-mount` module (2026-12-21). Scientific Computing's pages give the Mac routes as
`smb://istore/science-data-home`, `smb://nfs1/teraraid<x>` and `smb://cephfs2/`, all with
the LMB login. rogue reaches the lab only through bbaum-pc-5's subnet routes, one `/32` per
host (docs/lmb/compute.md), and those were added for the Ceph gateway and the machines we ssh
to, not for these servers. Before writing the mounts: does each server resolve and answer on
TCP 445 from rogue, and which share and path mounts, read and writes with the same
credentials and the same AppleScript mounter the module uses?

## Hypothesis and predictions
H1: the three names resolve through the tailnet's split DNS but **do not answer on 445**,
since no route covers them; each needs a `/32` added on bbaum-pc-5 and approved with
`neusis-ts-routes`. If they answer, the routes are already broader than documented.
H2: once reachable, the page's share names mount with the LMB login: `science-data-home` on
the Istore server (it maps to one's own folder and creates it on first login), `teraraid4`
on the NFS server, and on the cephfs2 gateway a share holding `kumar/`, by analogy with
`cephfs/kumar` on the first gateway. If not, the run lists what the mounter reports.

## Plan
1. `notes/runs/RUN-20261221-dh715y/run.sh` on rogue, phase `reach`: for each server (the Ceph
   gateway as the control), name resolution, the route Tailscale holds for its address (shown
   only as covered or not), and a TCP connect to 445. No credentials.
2. Where H1 holds, add the routes (bbaum-pc-5, then `neusis-ts-routes`) and rerun `reach`.
3. Phase `mount`, for each reachable server: mount the candidate share paths through
   AppleScript with the password from the agenix file on stdin (as the module does), count
   entries, write and remove a probe file where the directory is ours, unmount.

## Success criteria
Each of the three has a share path that mounts, lists and (in our own directory) writes from
rogue. Then the mounts go into rogue.nix with those exact values; any that cannot be reached
or mounted is reported to Ank with the reason, not configured.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

After the first run (2026-12-21): cephfs2 is configured on rogue (`lmb-cephfs2`, share
`cephfs2`, path `kumar`). H1 held for istore and nfs1 only; the run is repeated once Ank adds
their routes on bbaum-pc-5 (a step on that Windows machine, outside neusis). teraraid also
needs a directory first (`mkdir /teraraid<x>/kumar` on hex; teraraid4 was 97% full).

## Conclusion
*Draft, for Ank's review.* H1 held for istore and nfs1: neither was routed. H2 held where the
server was reachable: `cephfs2/kumar` (either Ceph gateway serves either filesystem) and, after
nfs1 was routed, `teraraid3/kumar` mount, list and write with the LMB login and the module's
AppleScript mounter; several shares mounted at once get `/Volumes/kumar`, `kumar-1`, ...,
which smb-mount follows by source. All three are configured on rogue (`lmb-cephfs2`, `lmb-teraraid`, `lmb-istore`). Istore's
name rotates over a pool of three nodes, so one `/32` reached it only some of the time; with
all three routed (Ank's call, RUN-20261221-ecmzca) `science-data-home` mounts every time and
opens one's own folder.
