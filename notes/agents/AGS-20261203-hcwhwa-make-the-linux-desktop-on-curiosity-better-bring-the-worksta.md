---
id: AGS-20261203-hcwhwa
type: agent_session
schema_version: 1
title: "Make the Linux desktop on curiosity better: bring the workstation bundles rogue has to curiosity where they make sense"
model: claude-opus-5-5
harness: claude-code
session_id: 9b085d1b-74e7-4533-a8e9-ec8f82dc15c8
host: curiosity
started: 2026-12-03T15:50+00:00
finished: 2026-12-03T17:22+00:00
created_entities: [PHS-20261203-hq5325, REV-20261203-hq26f8, EXP-20261203-hsfh03, RUN-20261203-hsfh3p, RUN-20261203-j5gngy]
edited_entities: [PRJ-0001]
outcome: done             # done | failed | aborted | pending
created: 2026-12-03
author: agent:claude-neusis-curiosity-linux
---

## Task
Ank, on curiosity under NixOS: a worktree for curiosity and a better Linux experience on it. Asked which areas: theming and fonts (the Nerd fonts are missing), apps (brave is missing), kanata on the built-in British keyboard (a picture of the layout to come), and Hyprland and niri last, GNOME staying the stable desktop. Phase [[PHS-20261203-hq5325]], review [[REV-20261203-hq26f8]].

## What happened
- curiosity's home had only the shared bundles plus secrets, deskflow and yajna; rogue's theming, browsers and packages were not in it.
- Theming: stylix's gnome and gtk targets were forced off for rogue; now `pkgs.stdenv.isLinux`. stylix only puts its fonts in home.packages, so home-manager's fontconfig is turned on for Linux (decided without asking: without it fontconfig neither finds the fonts nor applies stylix's default families).
- curiosity gets theming, browsers and _packages.nix; signal-desktop and unstable obsidian added to the Linux list (WhatsApp has no Linux build). All available on aarch64-linux (checked by eval).
- The first system build compiled Firefox ESR 140 for zotero 9 (Linux's zotero builds its own; no cache has it), locally on curiosity as it should (no builders). Stopped it and kept zotero to darwin; the rebuild needed only brave and obsidian repackaged. Committed as ea31ab4 after T0 384/384 and the system build.
- Keyboard: [[EXP-20261203-hsfh03]] with evtest. The first attempt caught typing from another session (outputs removed: keystrokes). The second ([[RUN-20261203-hsfh3p]]) gave Copilot (Shift+Meta+F23) and the ISO keys, but Fn+Esc toggled a firmware Fn lock mid-run, as Ank pointed out; [[RUN-20261203-j5gngy]] read the row in each lock state. Conclusion (draft): kanata on curiosity without custom.kbd's F row.
- Found on the way: GNOME runs the `us` xkb layout on this UK keyboard. Ank keeps it: rogue and Ank's other keyboard are US.
- Commits ea31ab4 (theming, apps) and e7f9470 (kanata), each after T0 and a system build on curiosity; not switched.
- Caps Lock is Esc in every custom.kbd layer (9f1906f), at Ank's request. Pulled origin/main (32 commits) and merged it into the branch (c33e0f9, one conflict in the project page's experiment list); then, at Ank's request, merged the branch into main (a50a07e) and pushed.
- T1 (`nix flake check --no-build --all-systems`) on curiosity failed three times, a different check each run (nixos-ghost001, home-ank@rogue, darwin-rogue), each with `error: path '<hash>-<name>' is not valid` for a store path that exists afterwards (agenix-rekey's rekeyed host dirs, a `-sources` path). Each check's drvPath evaluates alone, and all 95 checks across the three systems instantiate in one sequential `nix eval` of `builtins.getFlake`. No GC ran (nix-gc timer last 12-02, min-free 0); comin was deploying curiosity around the first run. Nix 2.34.9. Left as an open question on PRJ-0001 for Ank to take up in another session; the merge was pushed on the strength of T0, the curiosity build and the sequential eval.
- Left: Hyprland and niri ([[PHS-20261203-hq5325]]); Ank's sign-off of [[REV-20261203-hq26f8]] and [[EXP-20261203-hsfh03]]'s draft.
