---
id: EXP-20261229-1d6eyb
type: experiment
schema_version: 1
title: Does Brave keep appearance settings, a labs flag and a theme that are given to it from outside its own settings page?
asks: Does Brave keep appearance settings, a labs flag and a theme that are given to it from outside its own settings page?                # what it asks; with found:, its line in lists
found: "Yes for the settings and, with a policy, the theme; the flag only moves the Shields icon"
project: PRJ-0001
status: concluded
outcome: positive
review: pending
influenced_by: []
created: 2026-12-29
author: agent:claude
protocols: []
materials: []
tags: []
---

## Question
Can `neusis.brave` configure Brave by merging settings into the files of a closed profile
(`Default/Preferences`, and `Local State` for a `brave://flags` choice), and put the theme on
with a managed policy? On a Mac Brave starts without our command line, and on Linux
extensions named by files arrive disabled (curiosity, 2026-12-29).

## Hypothesis and predictions
If the merge holds: the new tab is black with a 24-hour clock alone, tabs are on the right, the
toolbar has no wallet, Leo, VPN, rewards or news button, and all keys are there after Brave
quits. If the flag does what its description says: no Shields icon in the address bar. If the
policy works: the theme is the profile's theme and Dark Reader is enabled, without a prompt.
If false, Brave resets the keys at start, the icon stays, or the theme installs but is not used.

## Plan
1. On curiosity, three throwaway profiles on virtual screens: fresh, merged, merged and policy.
2. Screenshots of the new tab and of a page; read the keys back after Brave quits.

## Success criteria
Each prediction seen in the screenshots and in the files. What fails is left out of the module.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Brave keeps settings merged into a closed profile's `Preferences` ([[RUN-20261229-1d7039]]), so
`neusis.brave.settings` can hold them. A managed policy installs and enables the theme and the
extensions on Linux, also where Brave had marked the theme as uninstalled. uBlock Origin does not
install from the policy.

One prediction failed: `brave-shields-page-info` takes the Shields icon out of the address bar
but puts it on the menu button. Ank chose to keep it in the address bar, so the flag, and with it
`Local State`, stays out of the module. That Brave Sync honours `keep_everything_synced` set this
way was not tested: it needs a real sync chain.
