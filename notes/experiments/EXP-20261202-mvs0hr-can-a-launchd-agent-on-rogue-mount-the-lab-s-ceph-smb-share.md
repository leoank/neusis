---
id: EXP-20261202-mvs0hr
type: experiment
schema_version: 1
title: Can a launchd agent on rogue mount the lab's Ceph SMB share with the password from the login keychain, unattended, and come back after the tailnet drops?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
review: pending
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-kw4ca5]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
Ank wants their Ceph space mounted on rogue, declared in neusis (2026-12-02). The lab's documented
Mac route is SMB through its Ceph gateway (`smb://cephfs`, LMB username and password), which rogue
reaches through bbaum-pc-5's subnet route (ports 445 and 139 answer). The design is a launchd agent
in ank's rogue home bundle that runs `mount_smbfs` at login and when the mount is gone. The
password is an agenix home secret (`lmbPassword`, Ank's decision): `mount_smbfs` reads a password
only from the keychain or from the URL (a command line `ps` shows), so the agent copies the
decrypted secret into the login keychain with `security -i` (commands on stdin, never in argv) and
mounts with `-N`. The keychain copy also outlives the agenix file, which macOS's cleaner removes
from `$TMPDIR` after 3 days unread ([[EXP-20261202-kw4ca5]]). Before building it: does
`mount_smbfs -N` (no prompt) find the password in the keychain, from a terminal and from a launchd
agent; which shares does the gateway offer; and how does a mount behave when the tailnet drops?

## Hypothesis and predictions
H1: with an internet-password item for `kumar@cephfs` (protocol `smb `), `smbutil
view -N` lists the shares and `mount_smbfs -N` mounts without a prompt. If false, the agent would
need the password elsewhere (an agenix home secret passed to `mount_smbfs` through a URL, which
puts it on a command line) or a different design.
H2: a launchd agent in the GUI session (`gui/<uid>`) can read the same keychain item, so the mount
works unattended at login.
H3 (later run): when the tailnet drops, the SMB mount hangs or goes stale rather than going away,
so the agent must check the mount and remount, not only run at load.

## Plan
1. Ank creates the secret (`agenix edit modules/secrets/ank/lmbPassword.age`, then `agenix
   rekey`); the home bundle declares it, and rogue is switched so it is decrypted.
   The run copies it into the keychain through `security -i` before testing.
2. `notes/runs/RUN-20261202-mvs1bz/run.sh` on rogue: show the keychain item's attributes only,
   list the shares with `smbutil view -N`, mount the first disk share (or `SHARE=`) with
   `mount_smbfs -N` into a temporary directory, write and remove a file, unmount; then the same
   mount from a throwaway launchd agent, which is booted out again.
3. A later run drops the tailnet briefly with the mount in place, for H3.

## Success criteria
H1 and H2 hold: the module mounts from the keychain. If either fails, the log says why and the
design changes before any module is written.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-mvs1bz]] keychain item, share list, `mount_smbfs -N` from a shell and from a launchd agent (waiting for the password in the keychain)

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
