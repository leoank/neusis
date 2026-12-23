---
id: EXP-20261202-mvs0hr
type: experiment
schema_version: 1
title: Can a launchd agent on rogue mount the lab's Ceph SMB share with the password from the login keychain, unattended, and come back after the tailnet drops?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
review: approved
approval: {by: ank, on: 2026-12-23, in: REV-20261202-jv6te8}
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-kw4ca5]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
asks: Can a launchd agent on rogue mount the lab's Ceph SMB share with the password from the login keychain, unattended, and come back after the tailnet drops?
found: null
---

## Question
Ank wants their Ceph space mounted on rogue, declared in neusis (2026-12-02). The lab's documented
Mac route is SMB through its Ceph gateway (`smb://cephfs`, LMB username and password), which rogue
reaches through bbaum-pc-5's subnet route (ports 445 and 139 answer). The design is a launchd agent
in ank's rogue home bundle that runs `mount_smbfs` at login and when the mount is gone. The
password is the existing agenix home secret `mailMrclmb` (the LMB account's password, already used for mail; Ank's decision): `mount_smbfs` reads a password
only from the keychain or from the URL (a command line `ps` shows), so the agent copies the
decrypted secret into the login keychain with `security -i` (commands on stdin, never in argv) and
mounts with `-N`. The keychain copy also outlives the agenix file, which macOS's cleaner removes
from `$TMPDIR` after 3 days unread ([[EXP-20261202-kw4ca5]]). Before building it: does
`mount_smbfs -N` (no prompt) find the password in the keychain, from a terminal and from a launchd
agent; which shares does the gateway offer; and how does a mount behave when the tailnet drops?

## Hypothesis and predictions
H1: with an internet-password item for `kumar@<gateway>` (protocol `smb `), `smbutil
view -N` lists the shares and `mount_smbfs -N` mounts without a prompt. If false, the agent would
need the password elsewhere (an agenix home secret passed to `mount_smbfs` through a URL, which
puts it on a command line) or a different design.
H2: a launchd agent in the GUI session (`gui/<uid>`) can read the same keychain item, so the mount
works unattended at login.
H3 (later run): when the tailnet drops, the SMB mount hangs or goes stale rather than going away,
so the agent must check the mount and remount, not only run at load.

## Plan
1. The secret is already decrypted on rogue (`mail.nix` declares it); the run copies it into
   the keychain through `security -i` before testing.
2. `notes/runs/RUN-20261202-mvs1bz/run.sh` on rogue: show the keychain item's attributes only,
   list the shares with `smbutil view -N`, mount the first disk share (or `SHARE=`) with
   `mount_smbfs -N` into a temporary directory, write and remove a file, unmount; then the same
   mount from a throwaway launchd agent, which is booted out again.
3. A later run drops the tailnet briefly with the mount in place, for H3.

## Success criteria
H1 and H2 hold: the module mounts from the keychain. If either fails, the log says why and the
design changes before any module is written.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv.

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
