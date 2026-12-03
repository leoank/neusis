---
id: EXP-20261203-hsfh03
type: experiment
schema_version: 1
title: What keycodes does curiosity's built-in keyboard (MKB0001, ISO UK) send for its Fn row with and without Fn, the Copilot key and the ISO keys, and on which input devices?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-03
author: agent:claude-neusis-curiosity-linux
protocols: []
materials: []
tags: []
review: pending
---

## Question
kanata's custom.kbd (agnosticModules/kanata) was written for rogue: it remaps `f1`…`f12` to Mac-style media keys and leaves the rest of an ANSI board alone. Before curiosity runs it, what does curiosity's built-in keyboard (MKB0001:00 0DB0:1606 on I2C, event1; brightness possibly from the ACPI Video Bus) send for each Fn-row key with and without Fn, for the Copilot key, and for the ISO keys (`\|` beside Z, `#~` beside Enter)?

## Hypothesis and predictions
H1: the row's media functions are the default (MSI's usual), so without Fn the keys send KEY_MUTE, KEY_VOLUMEDOWN, … on event1 (brightness on the Video Bus), and with Fn KEY_F1…KEY_F12. If so, custom.kbd's F-row layer would act only with Fn held and put the wrong functions there (brightness on F1/F2 where this board has mute/vol−); curiosity needs the F-row left out of the remap. If false (F1…F12 by default), the layer works but must be reordered to this board's icons.
H2: Copilot sends a chord, KEY_LEFTMETA + KEY_LEFTSHIFT + KEY_F23, so kanata can turn it into a single modifier only by matching that chord. If it sends one code (KEY_ASSISTANT, or a vendor scan with no keycode), a plain defsrc entry does.
H3: the ISO keys are KEY_102ND and KEY_BACKSLASH, which custom.kbd passes through (process-unmapped-keys).

## Plan
1. [[RUN-20261203-hsfh3p]]: evtest on event1 and the Video Bus for 150 s while Ank presses, in order, Esc and F1…F12 without Fn, the same with Fn, then Copilot, ⊞, alt gr, `\|`, `#~`, caps lock and prtsc; presses.tsv lists each press with its scan and key code.
2. [[RUN-20261203-j5gngy]]: Ank noticed Fn+Esc in the first run toggled the Fn lock, so neither of its passes had exactly one of Fn and the lock; the row in each state: A without Fn, B with Fn, then Fn+Esc, D without Fn, E with Fn.
3. Map the presses to the keys by their order, and write curiosity's kanata layout from the result.

## Success criteria
Every listed key accounted for in presses.tsv, its key code (or the absence of one) on a named device, with and without Fn for the top row; that decides whether curiosity runs custom.kbd as is, without its F-row layer, or with a layout of its own.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261203-hsfh3p]] evtest on event1 and the Video Bus while Ank pressed the protocol: Copilot is Shift+Meta+F23, the ISO keys 102ND and BACKSLASH; the Fn row sent the same media codes in both passes, but Fn+Esc between them toggled the Fn lock, so neither pass had Fn without the lock or the reverse
- [[RUN-20261203-j5gngy]] the row in each lock state: Fn+Esc toggles a firmware Fn lock; lock off, the row gives its media functions and Fn gives KEY_F1…F12; lock on, the reverse

## Conclusion
Written when status becomes `concluded`; an agent's draft waits for a human to approve it.

Draft ([[RUN-20261203-hsfh3p]], [[RUN-20261203-j5gngy]]). H1 holds once the Fn lock is accounted for: with the lock off the row sends its printed functions (mute, volume down and up, brightness down and up as consumer codes on the keyboard device itself, not the ACPI Video Bus; F4 as Ctrl+Meta+F24; F11 as Meta then P; F5–F8 and F12 nothing either device sees), and holding Fn sends KEY_F1…KEY_F12. Fn+Esc toggles a firmware Fn lock, sending no event, which swaps the two. The first run's second pass came after that toggle, which is why it matched the first. H2 holds: Copilot is Shift+Meta+F23 in one report. H3 holds: `\|` is KEY_102ND and `#~` KEY_BACKSLASH, passed through by custom.kbd.

For the project: the board already gives both layers, and switches between them, in firmware. custom.kbd's `f1`…`f12` remap, written for rogue's Apple keyboard, would only catch the F-codes and turn them into rogue's media order (Fn+F1 would become brightness down), so curiosity's kanata leaves the F row alone and keeps the rest of custom.kbd (home-row mods, the space nav layer). Copilot stays as it is: Shift and Meta arrive with F23, so a plain defsrc entry cannot make it one modifier. Open: the lock's state after a reboot or suspend, and where F5–F8 and F12 report, if anywhere.
