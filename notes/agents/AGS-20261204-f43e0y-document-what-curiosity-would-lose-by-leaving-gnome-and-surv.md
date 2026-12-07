---
id: AGS-20261204-f43e0y
type: agent_session
schema_version: 1
title: Document what curiosity would lose by leaving GNOME, and survey and compare the other Linux desktops, before the Hyprland work
model: claude-opus-5-5
harness: claude-code
session_id: 9b085d1b-74e7-4533-a8e9-ec8f82dc15c8
host: curiosity
started: 2026-12-04T13:46+00:00
finished: null
created_entities: [DOC-20261204-f43ecx]
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-04
author: agent:claude-neusis-curiosity-linux
---

## Task
Before the Hyprland work: a document listing what curiosity would lose by moving off GNOME, and a survey comparing the other popular Linux desktops. Ank chose a notebook report page.

## What happened
- Report [[DOC-20261204-f43ecx]], gdoc sync removed from its frontmatter (yajna's default), attached to PRJ-0001.
- Inventory from curiosity.nix, ank's bundles, anvesana's n1x-desktop (n1x-display-power drives mutter's DisplayConfig for refresh, VRR and HDR; n1x-pen writes GNOME's tablet dconf keys; n1x-mirror uses the ScreenCast portal) and the running session (portals gnome+gtk+gnome-keyring, gsd daemons, EDS, gvfs, localsearch, GDM's fingerprint PAM).
- Desktop survey delegated to a research agent (web, issue trackers, portal sources, nixpkgs evals). Checked myself before writing: the `.portal` interfaces of the pinned hyprland, kde, wlr and cosmic backends and unstable's hyprland, and the versions of GNOME, Plasma, COSMIC, Hyprland, niri, Sway and river's aarch64 status at the pin. All matched the agent's report.
- Main finding: only Plasma besides GNOME has RemoteDesktop with Clipboard, which the deskflow client needs; Hyprland has none (InputCapture only, from xdph 1.4), niri none and no HDR.
- Ank asked whether these desktops are libraries to build one's own on, how big mutter and niri are, and why remote input is hard. Measured with tokei on the pinned sources (mutter 50.6, gnome-shell 50.6, niri 26.04, smithay 0.7.0) and read niri PR #1966's diff stats and discussion through GitHub's API; added as section 5 of the report at Ank's request.
