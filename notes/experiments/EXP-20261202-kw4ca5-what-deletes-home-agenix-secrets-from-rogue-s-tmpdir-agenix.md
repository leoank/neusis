---
id: EXP-20261202-kw4ca5
type: experiment
schema_version: 1
title: What deletes home agenix secrets from rogue's $TMPDIR (agenix.d), on what rule, and why did some survive?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
review: pending
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
On 2026-12-02 the tailnet-admin OAuth clients on rogue were dangling links: home-manager's
agenix decrypts home secrets into `$(getconf DARWIN_USER_TEMP_DIR)/agenix.d/<generation>`
(the agenix home module's default on darwin, `age-home.nix`), and their files in generation
290740 (decrypted 2026-11-27 16:03) were gone while six others survived. They are not
provisioned differently: every home secret in `modules/users/ank` is a `rekeyFile` plus a
`path` symlinked into that directory. What deleted them, on what rule, and why did the
survivors survive? The answer picks the fix (system agenix under `/run/agenix` with
`owner`, a home `secretsDir` macOS does not clean, or re-running the agent on a timer).

## Hypothesis and predictions
H1: macOS's `dirhelper` cleans `DARWIN_USER_TEMP_DIR` and removes files not accessed for
about three days. If true: the survivors are secrets something reads often (atuin's key on
every shell start, nitya's tokens, `ociTfEnv`), the missing ones were unread since about
2026-11-29, the unified log shows dirhelper runs, and of the canaries planted with a
backdated access time, those older than the threshold are gone at the next check while the
ones with only a recent access time survive. If false: the canaries all survive, and the
cause is something else (an agenix activation of another home generation, a script).
H2: the cleaner keys on access time, not modification time: `atime-4d` (old atime, new
mtime) goes, as does `mtime-4d` (both old).

## Plan
1. `run.sh plant` on rogue (2026-12-02): inventory the current generation (names and
   `stat` only, never contents), list expected-but-missing secrets, dump dirhelper's job and
   7 days of its log, and plant canaries in `$TMPDIR` with access/modification times 0-10
   days old, plus one under an `agenix.d/1/` path.
   (Today's `launchctl kickstart` of `activate-agenix` re-created every secret at 17:5x, so
   the retrospective evidence is limited to the agent's log and the dirhelper log.)
2. `run.sh check` the next day or two (after a dirhelper run, overnight): which canaries
   are gone, and which secrets of today's generation.

## Success criteria
H1 is decided by the canaries: some gone and the pattern matches an age threshold. If H1
holds, the fix moves home secrets out of `$TMPDIR` (or to system agenix); if not, the logs
point at the deleter.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-kw4dfs]] inventory of `agenix.d`, dirhelper's job and log, canaries with backdated times planted 2026-12-02 and checked after (running)

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
