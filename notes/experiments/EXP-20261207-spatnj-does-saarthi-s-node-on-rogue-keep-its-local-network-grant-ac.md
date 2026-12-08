---
id: EXP-20261207-spatnj
type: experiment
schema_version: 1
title: Does saarthi's node on rogue keep its Local Network grant across a saarthi update when it runs from a copy signed as dev.leoank.saarthi?
project: PRJ-0001
status: active            # planned | active | paused | concluded | abandoned
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-07
author: agent:claude
protocols: []
materials: []
tags: [darwin, signing, saarthi]
review: pending
---

## Question
ADR-0022's second step: saarthi's node, a launchd agent of ank's on rogue, loses its Local
Network grant on every saarthi rebuild (the dialog returns). If the node runs from a copy in
`~/Library/Application Support/neusis/signed/dev.leoank.saarthi/` signed with
`neusis-codesign-ank`, does the grant given once survive the next saarthi update? The node
is started through `bash -c` and a neusis wrapper whose `bin/saarthi` execs the signed copy,
so this also asks whether macOS attributes the grant to the exec'd copy rather than the
bash or wrapper in front of it. Kanata's run of the same mechanism (EXP-20261123-gmpz81)
covers Input Monitoring for a root daemon, not Local Network for a user agent.

## Hypothesis and predictions
H1: Local Network is keyed on the designated requirement of the process that makes the
connection, which after the exec is the signed copy (`identifier "dev.leoank.saarthi" and
certificate root = H"<neusis-codesign-ank>"`), the same for every build.
- If H1 holds: after the first switch the dialog asks once, naming saarthi; after the next
  saarthi update the sign agent's log shows a new store path signed, the node restarts on
  the new copy, and no dialog appears; the node reaches LAN addresses (its LAN peers, the
  hub over the tailnet keeps working either way).
- If H1 is false: the dialog returns after the update, or names bash, which would mean the
  grant follows the launchd job's first program and the wrapper approach is wrong.

## Plan
1. Build the wiring (saarthi-node-secrets bundle, darwin only): the key as a home secret, a
   launchd agent that signs `saarthi` with `mkSignScript` and restarts the node agent, and
   `services.saarthi-node.package` replaced by a wrapper that execs the signed copy.
2. ank creates the key (`docs/darwin-signing.md`), rekeys, switches, and grants Local Network
   once if asked. Record the state with the run's script (`before`).
3. ank updates saarthi (`nix flake update saarthi`), switches or lets comin deploy. Record
   with the run's script (`after`), and ank notes whether the dialog came back.

## Success criteria
- `after`: the stamp names the new saarthi store path, the copy's designated requirement is
  identical to `before`'s, the node's process runs the signed copy, and no Local Network
  dialog appeared after the update (ank's observation). Any dialog after the update is a
  failure.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261207-sphh8y]] the signed copy's state on rogue before and after a saarthi update (pending: ank's key, then the update)
- [[RUN-20261207-sphh8y]] compute run, not yet described

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
