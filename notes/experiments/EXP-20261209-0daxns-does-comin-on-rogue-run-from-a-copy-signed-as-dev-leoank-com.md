---
id: EXP-20261209-0daxns
type: experiment
schema_version: 1
title: Does comin on rogue, run from a copy signed as dev.leoank.comin and granted App Management once, update apps macOS has locked, and keep that grant across a comin rebuild?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-09
author: agent:claude
protocols: []
materials: []
tags: [darwin, signing, comin, auto-update]
review: pending
asks: Does comin on rogue, run from a copy signed as dev.leoank.comin and granted App Management once, update apps macOS has locked, and keep that grant across a comin rebuild?
found: null
---

## Question
comin's deploy of 8e363f9 on rogue (2026-12-08 23:40) failed in home-manager's app copy:
rsync was refused ("Operation not permitted") inside WhatsApp, Signal and Brave in
`~/Applications/Home Manager Apps`, apps macOS had locked under App Management after they
ran. comin's root daemon has no App Management. If comin runs from a copy of its binary
(`.comin-wrapped`, behind nixpkgs' wrapper) signed as `dev.leoank.comin` with the system key
(ADR-0022), and ank grants that copy App Management once, does the next deploy that updates
a locked app succeed, and does the grant survive a comin rebuild? The activation's rsync is
a descendant of comin (comin → activate → home-manager → rsync), so this also asks whether
macOS checks App Management against comin as the responsible process.

## Hypothesis and predictions
H1: App Management is checked against the responsible process, comin's daemon, and keyed on
its designated requirement, the same for every build.
- If H1 holds: with the grant, a deploy that changes a locked app (any fresh-apps or nixpkgs
  bump of WhatsApp, Signal, Brave) succeeds, with no "Operation not permitted" in
  /var/log/comin.log; after a comin update (the copy re-signed, `comin-sign.log` names the
  new build) such a deploy still succeeds without granting again.
- If false: the copy still fails with the grant (the check is against another process, the
  rsync or home-manager's activation), or it works once and fails after a comin update (the
  grant follows the build, not the requirement).

## Plan
1. Build it: `neusis.services.auto-update.darwin.signing` (a `comin-sign` launchd daemon with
   mkSignScript, the daemon started through comin's own wrapper with only its exec pointed at
   the copy), enabled on rogue with neusisCodesignSystem.
2. ank runs one manual switch from kitty (it gets rogue current and copies the apps), then
   grants App Management to
   `/Library/Application Support/neusis/signed/dev.leoank.comin/comin`.
3. The next comin deploy that changes a locked app: record from comin.log and the deploy log.
4. After the next comin version bump: the same again.

## Success criteria
- Step 3 succeeds with no "Operation not permitted" from the app copy.
- Step 4 succeeds too, with comin-sign.log showing the new build signed and the same
  designated requirement, and no new grant.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
