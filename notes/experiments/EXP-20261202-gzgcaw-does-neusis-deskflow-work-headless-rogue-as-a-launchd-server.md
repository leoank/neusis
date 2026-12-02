---
id: EXP-20261202-gzgcaw
type: experiment
schema_version: 1
title: "Does neusis.deskflow work headless: rogue as a launchd server, curiosity as a GNOME Wayland client, TLS pinned, layouts switched at runtime?"
project: PRJ-0001
status: planned           # planned | active | paused | concluded | abandoned
review: pending
outcome: null             # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-02
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
`homeModules.deskflow` runs Deskflow 1.27's headless `deskflow-core` instead of the GUI: on
rogue as a launchd agent (the server, from the cask's /Applications/Deskflow.app), on
curiosity as a systemd user service in the GNOME Wayland session (a client). Its layouts are
profiles switched at runtime with `deskflow-switch`, and TLS pins each peer's fingerprint.
Does that work on the real machines?

Checked before (2026-12-02, rogue): the generated settings and layout load in deskflow-core
1.27 (after moving the screens into the settings, which 1.27 reads instead of a `screens`
section); started from a terminal it stops at "assistive devices does not trust this
process"; `deskflow-switch fingerprint` prints rogue's recorded fingerprint.

## Hypothesis and predictions
H1 (rogue): with Accessibility granted, the launchd agent serves; the grant to the Deskflow
app may or may not cover deskflow-core started by launchd (if not, granting deskflow-core
itself does, and it survives cask updates since the path is fixed).
H2 (curiosity): the client under GNOME Wayland drives input through the RemoteDesktop
portal; GNOME asks once, and the restore token (Deskflow's state file) spares later starts.
H3: TLS holds both ways: curiosity accepts rogue (fingerprint pinned) and rogue accepts
curiosity once its fingerprint is in neusis; an unknown client is refused.
H4: `deskflow-switch college|office` changes the layout within seconds, without a rebuild,
and a rebuild keeps the picked layout.

## Plan
After curiosity is installed, and with the Deskflow GUI quit on rogue (it serves on the same
port; take it out of the login items):
1. Deploy rogue and curiosity. On curiosity `deskflow-switch fingerprint`; add it to
   `fingerprints` in users/ank/services/deskflow.nix; deploy rogue again.
2. `bash notes/runs/RUN-20261202-gzgcdc/run.sh` on both; grant Accessibility on rogue as
   needed, answer GNOME's prompt on curiosity.
3. Move the pointer across and type on curiosity; copy text across (clipboard).
4. `run.sh switch` on rogue; check the pointer leaves on the new side.
5. Rebuild rogue's home; check the layout picked stays.

## Success criteria
H1-H4 hold. A failure names what to change: a separate Accessibility grant (documented in the
module), a portal problem on GNOME (anvesana/n1x or the deskflow package), or the switch.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-gzgcdc]] the deskflow service on rogue and curiosity after deploying: state, log, TLS, a runtime switch (planned)

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.
