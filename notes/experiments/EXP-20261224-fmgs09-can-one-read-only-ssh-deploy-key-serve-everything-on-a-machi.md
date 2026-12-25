---
id: EXP-20261224-fmgs09
type: experiment
schema_version: 1
title: "Can one read-only ssh deploy key serve everything on a machine that reads a private fleet repository: comin, a home that updates itself, its build, and the switch check?"
asks: "Can one read-only ssh deploy key serve everything on a machine that reads a private fleet repository: comin, a home that updates itself, its build, and the switch check?"                # what it asks; with found:, its line in lists
found: "Yes: one read-only deploy key serves the follower, its build and the switch check against GitHub, and comin against a server in a VM"               # what came of it, written when it is concluded
project: PRJ-0001
status: concluded            # planned | active | paused | concluded | abandoned
outcome: positive             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-24
author: agent:claude-neusis-cleanup-rebelfleet
protocols: []
materials: []
tags: []
review: approved
approval: {by: ank, on: 2026-12-25, in: REV-20261224-fe1ks4}
---

## Question
rebelfleet will be private (D3), and four things on a machine read the repository today without a
credential (`docs/cleanup-plan.md` phase 8, step 9): comin's fetch, the home follower's `git
ls-remote` and `git fetch`, its `nix build github:<repo>/<rev>`, and the switch check's call of
GitHub's compare API. Can one GitHub deploy key, read-only and good for this one repository, serve
all of them over ssh? A token would need renewing, is an account's rather than a repository's, and
nix would need it in a second place (`access-tokens`).

## Hypothesis and predictions
H1: it can, if the follower builds from what it has fetched and the switch check decides from a
fetch of its own. If H1 is true we expect, with nothing but the key: (a) the branch heads, a
partial fetch of the commits, their ancestry and `git verify-commit` as over https; (b) the same
derivation for a home from a shallow bare fetch of the one commit as from a full checkout; (c) the
right answer of the switch check for a commit on a branch, behind it, ahead of it, and never
pushed, at a cost of seconds; (d) comin deploying a signed head and refusing an unsigned one, as in
`vm-auto-update` now. If it is false we expect one of these to ask for a password, a token, or a
history the fetch did not bring.

Beforehand, 2026-12-24: rogue, ghost001, curiosity, oppy, spirit, karkinos and lgspark1, 4 and 5
reach github.com on port 22 with GitHub's published host key.

## Plan
1. `run.sh` serves a repository through an sshd of its own, on loopback, to one key that is allowed
   `git-upload-pack` only; the repository is rebelfleet as built so far. It does (a) to (c).
   `GIT_URL` and `KEY` run it against another server: GitHub, once rebelfleet is there.
2. comin (d) in `vm-auto-update`, with its remote over ssh.
3. On GitHub: 1. again, with a deploy key Ank adds; and comin on one NixOS machine and on rogue, at
   the cutover, before anything depends on it.

## Success criteria
(a) to (d) as predicted against the sshd; then (a) to (c) on GitHub. Until 3. is run the conclusion
says what is not shown.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-24, resting on [[RUN-20261224-fmgxdz]] (an sshd of the run's own),
[[RUN-20261224-j8xt3e]] (GitHub) and `vm-auto-update` (comin).

H1 holds. With nothing but a read-only deploy key, against GitHub: the follower's branch heads, commits
and signature check work; a home from a shallow fetch of one commit is the same derivation as from a
full clone; the switch check allows what a branch has and refuses a commit never pushed; and GitHub
refuses a push. A fetch takes one to three seconds. comin deploys signed heads and refuses unsigned
ones over ssh with such a key, once it is told the user to log in as.

Not shown: comin against GitHub itself, only against a server in a VM, so it is watched on the first
machine at the cutover; and the key as a secret on a real machine. Nor did this experiment ask what
comin does when its repository changes: it refuses the new one's commits, which the pre-review found and
`auto-update` now sees to.

For the project: ADR-0053 can stand as proposed, and rebelfleet can stay private with one key.
