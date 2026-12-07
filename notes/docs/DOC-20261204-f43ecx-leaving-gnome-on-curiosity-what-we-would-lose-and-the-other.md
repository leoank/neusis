---
id: DOC-20261204-f43ecx
type: doc
schema_version: 1
title: "Leaving GNOME on curiosity: what we would lose, and the other desktops compared"
kind: report               # meeting | proposal | report | admin | logistics | note
status: draft             # draft | final | archived
date: 2026-12-04
project: PRJ-0001
created: 2026-12-04
author: agent:claude-neusis-curiosity-linux
tags: []
---

## Purpose
Before curiosity tries Hyprland and niri ([[PHS-20261203-hq5325]]): what GNOME does on this machine today that another desktop would have to replace, and how the popular Linux desktops compare on the things this machine needs. It is the input to a later decision record on curiosity's desktop, and to the experiments that decision rests on. For Ank.

One framing point first. Trying another desktop does not remove GNOME: GDM (or any greeter) lists every installed session, so everything below is lost only while signed in to the other session, and only for good if GNOME is ever removed.

## Body

### 1. What GNOME does for curiosity today
Gathered on 2026-12-04 from `modules/machines/curiosity.nix`, ank's home bundles, anvesana's `nixosModules.n1x-desktop` (anvesana `nix/n1x-desktop.nix`, `docs/n1x-linux.md`) and the running session (its portals, user services and PAM stacks).

**Hardware support written against GNOME** (anvesana `n1x-desktop`; the biggest porting cost)

| What | How it works on GNOME | Elsewhere it needs |
|---|---|---|
| Refresh rate by power source: 120 Hz on AC, 60 Hz on battery, VRR when offered; re-applied after lid open and resume | `n1x-display-power` drives mutter's `org.gnome.Mutter.DisplayConfig` (`gdctl`) and listens to its `MonitorsChanged` | a rewrite per compositor (`hyprctl`, `niri msg output`, `kscreen-doctor`, `swaymsg`); niri also answers part of Mutter's DisplayConfig, without VRR or colour mode |
| HDR on the OLED at login (`n1x.hdr`, BT.2100) | the same script, through mutter's colour mode | a compositor with HDR (Plasma, Hyprland; Sway and labwc on the Vulkan renderer only); niri and COSMIC have none |
| Pen pressure feel (`n1x-pen`) | GNOME's tablet/stylus dconf keys (`pressure-range`, `pressure-curve`) | Plasma's tablet settings; on Hyprland and niri no pressure-curve setting was found (unverified) |
| Auto-rotate and on-screen keyboard in tablet mode | GNOME reads iio-sensor-proxy and shows its own keyboard when `SW_TABLET_MODE` (from `n1x-tablet-mode`) is on | Plasma does both; on Hyprland, niri and Sway a helper (iio-hyprland, iio-niri, rot8) and an OSK (wvkbd, squeekboard) plus scripts |
| Mirroring the panel on an external monitor (`n1x-mirror`) | the ScreenCast portal | ScreenCast exists on every candidate; wlroots compositors also have wl-mirror |
| Power profiles in quick settings | GNOME's UI over the power-profiles API, served by tuned-ppd | Plasma's own; on Hyprland and niri a shell's widget or `powerprofilesctl` |
| Settings > Wacom Tablet for the ELAN pen | the libwacom entry anvesana adds | libwacom is shared; the settings UI is GNOME's (or Plasma's) |

Not tied to GNOME, and kept under any desktop: keyboard and touchpad off in tablet mode (libinput reacts to the synthesized switch, with the internal-keyboard quirk), iio-sensor-proxy itself, lid suspend (logind), tuned and `n1x-gpu-boost`, the speaker DSP, VA-API.

**Sign-in, lock and secrets**

| What | Today | Elsewhere |
|---|---|---|
| Fingerprint login next to the password login | GDM's `gdm-fingerprint` PAM service; the finger leaves the keyring locked, a password login unlocks it ([[EXP-20261201-gn4g57]]) | GDM can stay as the greeter for any session; else greetd (regreet, tuigreet, dms-greeter) or Plasma's login manager |
| Fingerprint or password at the lock screen, at the same time | GNOME Shell's lock screen | Plasma (separate fingerprint PAM stack), hyprlock (`auth:fingerprint`), DMS and Noctalia locks; swaylock cannot (PAM runs one method after the other) |
| Keyring unlocked at login, Secret portal | `pam_gnome_keyring` plus the gnome-keyring portal | gnome-keyring runs without GNOME (`services.gnome.gnome-keyring`), but needs wiring into the other session's PAM and portal config |
| Polkit password prompts (fingerprint works there too) | GNOME Shell's agent | hyprpolkitagent, polkit-gnome, or a shell's agent; Plasma has its own |
| sudo with a finger | fprintd PAM | the same: not GNOME's |

**ank's own setup**

| What | Today | Elsewhere |
|---|---|---|
| Deskflow client (rogue's keyboard and mouse, clipboard both ways) | the RemoteDesktop portal with EIS input and its Clipboard, from xdg-desktop-portal-gnome, with a restore token ([[RUN-20261202-gzgcdc]]) | **the hardest gap.** Only Plasma's portal has RemoteDesktop + Clipboard. Hyprland's has neither (only third-party portals, with no clipboard); niri has no RemoteDesktop; COSMIC has input from 1.11 but no clipboard; wlroots portals have none |
| Theme | stylix's gnome and gtk targets, with our reload hook | stylix also themes Hyprland, Sway, KDE and others (per-target) |
| Keyboard layout (US) | GNOME's input sources setting | the compositor's own xkb config; kanata is unaffected (it sits below the compositor) |
| Scaling | 1.5 on the 3840x2400 panel (mutter's fractional scaling) | every candidate does fractional scaling; X11 apps differ (Plasma best, niri via xwayland-satellite, Sway blurry) |
| Wallpaper, Log Out in the menu | `extraGSettingsOverrides` | the session's own settings |

**What the GNOME session bundles** (would have to be chosen piece by piece): quick settings for Wi-Fi, Bluetooth, sound, dark mode and night light; notifications and volume/brightness pop-ups; the Settings app (displays, network, printers, users); Files with gvfs (phones over MTP, network shares, trash, automount); GNOME Online Accounts and evolution-data-server (calendar in the shell); file search (localsearch); screenshots and screen recording; IBus input methods; accessibility (Orca, magnifier); USB protection; Console. Most run outside GNOME (`services.gvfs`, a shell, Nautilus), but someone has to pick and wire them; DankMaterialShell (now Dux Shell) and Noctalia cover the bar, quick settings, notifications, lock and polkit in one piece on Hyprland and niri.

**Work verified on GNOME that another session would have to verify again**: fingerprint at login, lock and sudo ([[EXP-20261201-gn4g57]]); deskflow with clipboard ([[RUN-20261202-gzgcdc]], [[EXP-20261202-gzgcaw]]); anvesana's tablet-mode, refresh-rate, HDR and mirror runs.

### 2. The desktops compared
Survey of 2026-12-04, by a research agent reading release notes, docs, issue trackers and portal sources; the portal interfaces, nixpkgs versions and river's aarch64 status were then checked against the pinned packages (`.portal` files of the built backends, `nix eval` of curiosity's pkgs). Our nixpkgs pin is nixos-26.05 from June; `pkgs.unstable` (2026-12-01) is much newer for several of these.

**Versions, health, NVIDIA, Nix**

| Desktop | Upstream now | nixpkgs pin / unstable (aarch64) | Paradigm | NVIDIA | Nix config |
|---|---|---|---|---|---|
| GNOME | 51.1 | 50.6 / 51.1 | floating | supported; in use on this N1X | dconf (HM `dconf.settings`) |
| KDE Plasma 6 | 6.8.3 (6.6 is the LTS) | 6.6.6 / 6.8.3 | floating, tiling option | supported | plasma-manager (external) |
| COSMIC | epoch 1.12 | 1.2.0 / 1.11.0 | floating + auto-tiling | supported on paper, open NVIDIA bugs | cosmic-manager (external, small) |
| Hyprland | 0.57.2 | 0.55.4 / 0.57.2 | dynamic tiling | "no official support"; Omarchy runs it on N1x laptops with aarch64 patches nixpkgs lacks | HM `wayland.windowManager.hyprland` (Lua config since 0.57) |
| niri | 26.04 | 26.04 / 26.04 | scrollable tiling | works with a VRAM app profile; no explicit sync; screencast memory leak reported on our driver 615.78.08 (niri #4729) | niri-flake `programs.niri.settings` |
| Sway | 1.12 | 1.12 / 1.12 | i3 tiling | unsupported, no longer refuses | HM `wayland.windowManager.sway` |
| river | 0.5 | not built for aarch64 / 0.5.2 | tiling, external WM | unsupported (unverified) | HM module |
| labwc, Wayfire | 0.20.3, 0.11.0 | 0.9.7 / 0.20.2; 0.10.1 | stacking; floating + effects | unofficial (unverified) | HM modules |
| Xfce, Cinnamon, Budgie, LXQt, MATE | Wayland experimental, or borrowed from labwc / Wayfire | available | floating | via the compositor | dconf / xfconf / ini |

**Portal interfaces** (backend's `.portal` file at the pin unless noted; a listed interface still has to work with its compositor)

| Backend | ScreenCast | RemoteDesktop + EIS | Clipboard | InputCapture | GlobalShortcuts |
|---|---|---|---|---|---|
| gnome (GNOME; niri borrows it) | yes | yes (not under niri) | yes (not under niri) | yes (not under niri) | yes (not under niri) |
| kde (Plasma 6.6.6) | yes | yes | yes | yes | yes |
| hyprland 1.3.12 / unstable 1.5.0 | yes | no | no | no / yes | yes |
| cosmic 1.2.0 / unstable 1.11.0 | yes | no / yes | no | no | no |
| wlr (Sway, river, labwc, Wayfire) | yes | no | no | no | no |

**Laptop and 2-in-1**

| Desktop | Fractional scaling | Tablet mode, auto-rotate, OSK | VRR | HDR | Mirroring | Display scripting |
|---|---|---|---|---|---|---|
| GNOME | yes | automatic | yes | yes | yes (not on this panel: no shared mode; n1x-mirror) | `gdctl`, Mutter DisplayConfig |
| Plasma | yes, best for X11 apps | automatic (auto-rotate "only in tablet mode"), plasma-keyboard | yes | yes | yes | `kscreen-doctor` |
| COSMIC | yes | OSK only; no auto-rotate | yes (unverified) | no | unverified | cosmic-randr (unverified) |
| Hyprland | yes | switch binds + iio-hyprland + wvkbd/squeekboard | yes | yes | yes | `hyprctl` (0.57 changed it) |
| niri | yes | switch events spawn scripts; iio-niri; wvkbd | yes | no | no (wl-mirror) | `niri msg output`, partial Mutter DisplayConfig |
| Sway | yes (X11 apps blurry) | bindswitch + scripts | yes | Vulkan renderer only | no (wl-mirror) | `swaymsg output` |

**Sign-in and session pieces**

| Desktop | Lock: finger and password together | Greeter | Polkit, notifications, quick settings |
|---|---|---|---|
| GNOME | yes | GDM | built in |
| Plasma | yes (since 6.0) | Plasma login manager or SDDM | built in |
| COSMIC | unverified | cosmic-greeter | built in |
| Hyprland | hyprlock: yes | greetd, GDM | hyprpolkitagent + a shell |
| niri | through the chosen locker (hyprlock, DMS, Noctalia) | greetd, GDM | a shell |
| Sway | swaylock: no | greetd | assembled by hand |

**Shells for Hyprland and niri**: DankMaterialShell, renamed Dux Shell in 2.0 (Quickshell + Go; bar, control centre, notifications, fprintd lock, polkit, greetd greeter; NixOS modules `programs.dms-shell`, `services.displayManager.dms-greeter` at the pin; recent fingerprint-after-suspend bugs); Noctalia v5 (native C++, no Quickshell; TOML + GUI; lock, polkit, OSD, greeter; 5.0.1 at the pin); Caelestia (Hyprland only); Waybar or AGS (assemble the rest yourself). None of them adds the missing portals.

### 3. Fit for curiosity
Not a choice yet: what each candidate means on this machine.

- **GNOME** covers everything in section 1 today; its costs are the ones already worked around (mutter resets the mode after resume, `--persistent` prompts).
- **KDE Plasma** is the only other desktop with every portal deskflow uses (clipboard writes were buggy before about 6.7; the pin has 6.6.6, unstable 6.8.3), plus HDR, VRR, mirroring, automatic tablet mode with auto-rotate and a keyboard, and a fingerprint lock. No reports of it on N1x were found.
- **Hyprland** has the best evidence on this SoC family (Omarchy, 2026-10, with nvidia-open 615.78.08) but needed aarch64 patches nixpkgs does not carry; it has HDR, VRR, mirroring and hyprlock's fingerprint, and InputCapture (deskflow *server*) from xdph 1.4. The deskflow *client* does not work without a third-party portal, and then without clipboard. The pin's 0.55.4 is old; 0.57 changed the config language to Lua and broke `hyprctl keyword`.
- **niri** misses HDR, mirroring and RemoteDesktop on this machine, and its open screencast leak was reported on our exact driver, which would hit n1x-mirror. Tablet handling is scripts.
- **COSMIC** has no HDR, no auto-rotate, and deskflow input without clipboard only from 1.11 (unstable).
- **Sway, river, labwc, Wayfire, and the Xfce / Cinnamon / Budgie / LXQt / MATE family**: wlroots portals without RemoteDesktop and weak 2-in-1 support; river is not even built for aarch64 at the pin. They fit this machine poorly.

### 4. What needs an experiment before any decision
1. Hyprland 0.57.2 (unstable) on N1X without Omarchy's patches: starts, survives suspend, resume and a dock.
2. Deskflow client on Hyprland through xdg-desktop-portal-hypr-remote or xdph PR #448: input, and whether any clipboard works.
3. niri 26.04 on NVIDIA open aarch64: idle VRAM with and without the heap-reuse profile, frame pacing, memory during an n1x-mirror screencast (#4729).
4. niri's partial Mutter DisplayConfig: does `n1x-display-power` switch refresh there, and what happens to VRR.
5. Plasma 6.8.3: deskflow client with clipboard both ways; auto-rotate and plasma-keyboard from the synthesized tablet switch; HDR with VRR; `kscreen-doctor` refresh switching.
6. Any non-GNOME session: libinput turning off keyboard and touchpad from the synthesized switch; iio-hyprland / iio-niri rotating output, touch and pen together.
7. Lock screens: hyprlock and the DMS / Noctalia locks with fprintd after s2idle resume, the password usable while the reader waits.
8. Pen pressure on Hyprland and niri (no `pressure-range` equivalent found).
9. HDR on Hyprland on N1X against GNOME's.

### 5. Writing a desktop of our own
Ank asked (2026-12-04) whether these projects are libraries one could build a desktop for curiosity on. Some are:

| Build on | What it is | Used by | Inherited | Still to write |
|---|---|---|---|---|
| libmutter (C/GObject; JS or anything with GObject introspection on top) | GNOME's compositor as a library; GNOME Shell is a JS program on it | GNOME Shell, Gala (elementary), Muffin (Cinnamon's fork) | everything in section 1 that is mutter's: the RemoteDesktop + Clipboard and ScreenCast backends, HDR, VRR, DisplayConfig (anvesana's scripts), tablet mode and auto-rotate, NVIDIA support | window policy and the shell UI; the API changes every GNOME release and is not promised stable outside GNOME Shell |
| Smithay (Rust) | compositor building blocks | niri, cosmic-comp, xfwl4 | protocols, DRM/KMS, libinput, renderers, a libei backend (2026) | the compositor, output config, HDR, every portal backend |
| wlroots (C) | the other compositor library | Sway, labwc, Wayfire, river | as Smithay | as Smithay; NVIDIA officially unsupported |
| river 0.4+ | compositor with the window manager as a separate process | river | all but layout and policy | the window manager; wlr portal only, and not built for aarch64 at our pin |
| a shell on an existing compositor (Quickshell, AGS) | bar, launcher, lock, notifications | DMS / Dux, Noctalia, Caelestia | the compositor, gaps included | UI only |

A cheaper experiment first: PaperWM (148 in our nixpkgs, declaring GNOME Shell 45–50) gives niri-style scrollable tiling as a GNOME Shell extension, keeping everything mutter does.

**Sizes** (tokei, code lines without comments or blanks, the versions in our nixpkgs pin):

| | Code lines | What is in it |
|---|---|---|
| libmutter 50.6 | ~395k C and headers | clutter + cogl, its own scene graph and GL layer (~115k); backends (~88k, of which native DRM/KMS ~40k); Wayland (~40k); core (~30k); compositor (~16k); an X11 window manager (~15k plus its X11 backend); tests (~76k) |
| GNOME Shell 50.6 on top | ~143k (76k JavaScript, 67k C) | panel, overview, lock, notifications, quick settings, extensions |
| niri 26.04 | ~75k Rust | layout, config, IPC, screencasting, its partial Mutter D-Bus APIs, rendering |
| Smithay 0.7.0 (niri's library) | ~89k Rust | DRM/KMS and renderer backends (~36k), Wayland protocols (~25k), Xwayland (~5k), input (~4k), desktop helpers (~4k) |

A GNOME-class desktop is ~540k lines; niri with its library ~165k. The difference is roughly section 1: an X11 window manager, its own scene graph, HDR and colour management, remote access, and fifteen years of hardware quirks.

**Why remote input (the deskflow client) is hard.** In mutter it is only ~3.5k lines (`meta-remote-desktop-session.c` and the `meta-eis*` files); niri's attempt, PR #1966 (+2150 lines, 18 files, open since 2025-07), is still unmerged. The code is not the hard part:

1. Five hops with their own state: the app (libportal) → xdg-desktop-portal → the desktop's portal backend (consent dialog, permissions, restore tokens) → the compositor's private D-Bus API (`org.gnome.Mutter.RemoteDesktop` on GNOME; niri imitates it so it can reuse xdg-desktop-portal-gnome) → the compositor's input pipeline over an EIS (libei) socket. A session has to start, stop and be revoked consistently across all of them; ending GNOME's sharing indicator ended deskflow's session ([[RUN-20261202-gzgcdc]]).
2. Absolute pointer motion is mapped onto screencast streams (EI regions), so remote input inherits PipeWire buffer negotiation. That is where niri's PR stood in Oct–Nov 2026: "error alloc buffers" once gnome-remote-desktop made explicit sync mandatory, which niri lacks (and which is the NVIDIA-sensitive part); the branch had also hard-coded the monitor `DP-2`.
3. Injected key codes are read against the compositor's keymap, and clients must be told when the layout or modifiers change; still open in the PR in January 2026.
4. The clipboard is its own subsystem: the compositor acts as a hidden client owning and reading selections, passing data both ways through file descriptors with MIME negotiation, mediated by the portal. The PR's author called it "annoying"; it is still missing. It is also why deskflow needs libportal 0.10 or newer, and why its clipboard silently did nothing at first here.
5. Wayland's security model forbids input injection and screen reading by design; remote desktop is the deliberate, consent-gated exception, so every path is gated.
6. The D-Bus side and the compositor's main loop run concurrently; the PR's author found that harder than the EIS part, which Smithay now provides (`smithay::backend::libei`, 2026).

Mutter gets away with 3.5k lines because everything around it already exists there: screencasting (~8k), the clipboard internals, the portal backend, and libei itself, designed by GNOME/Red Hat developers. For a desktop of our own this is the strongest argument for libmutter: the hardest item in section 1 comes with it, whereas on Smithay the D-Bus API, the screencast coupling, explicit sync and the clipboard remain to be written.

### Sources
Primary sources the survey rests on (fetched 2026-12-04): Hyprland 0.57 notes https://hypr.land/news/update57/ ; xdph releases and PRs https://github.com/hyprwm/xdg-desktop-portal-hyprland/releases , https://github.com/hyprwm/xdg-desktop-portal-hyprland/pull/448 ; Omarchy N1x support https://github.com/omacom/omarchy-pkgs/pull/930 , https://github.com/omacom/omarchy/pull/14820 ; hyprlock https://wiki.hypr.land/hypr-ecosystem/user/hyprlock/ ; niri 26.04 https://github.com/niri-wm/niri/releases/tag/v26.04 , NVIDIA wiki https://github.com/niri-wm/niri/wiki/Nvidia , screencast leak https://github.com/niri-wm/niri/issues/4729 , RemoteDesktop PR https://github.com/niri-wm/niri/pull/1966 , DisplayConfig https://github.com/niri-wm/niri/blob/main/src/dbus/mutter_display_config.rs , switch events https://niri-wm.github.io/niri/Configuration:-Switch-Events.html , niri-flake https://github.com/sodiboo/niri-flake ; Plasma 6.8 https://9to5linux.com/kde-plasma-6-8-desktop-environment-officially-released-heres-whats-new , portal clipboard bug https://bugs.kde.org/show_bug.cgi?id=511989 , deskflow RemoteDesktop PR https://github.com/deskflow/deskflow/pull/9431 ; COSMIC portal https://github.com/pop-os/xdg-desktop-portal-cosmic , NVIDIA bug https://github.com/pop-os/cosmic-comp/issues/2885 , auto-rotate https://github.com/pop-os/cosmic-epoch/issues/241 ; Sway 1.12 https://github.com/swaywm/sway/releases/tag/1.12 ; labwc 0.20 https://github.com/labwc/labwc/releases/tag/0.20.0 ; river https://codeberg.org/river/river/releases ; Dux Shell 2.0 https://duxlabs.dev/blog/v2-0-release , DMS lock https://danklinux.com/docs/dankmaterialshell/lock-screen-authentication , https://github.com/AvengeMedia/DankMaterialShell/issues/3774 ; Noctalia https://docs.noctalia.dev/noctalia/v5.1.0/configuration/shell/ ; GNOME 51 https://www.omgubuntu.co.uk/2026/09/gnome-51-released . Remote input: niri PR https://github.com/niri-wm/niri/pull/1966 and its discussion (read 2026-12-04), Smithay's libei backend https://github.com/Smithay/smithay/pull/2051 , gnome-remote-desktop's explicit sync https://gitlab.gnome.org/GNOME/gnome-remote-desktop/-/merge_requests/383 . Sizes: tokei over mutter-50.6.tar.xz, gnome-shell-50.6.tar.xz, niri 26.04's source and the smithay-0.7.0 crate from its cargo vendor, as pinned. Claims the survey could not confirm are marked "unverified" in the tables.

## Next steps
- [ ] Ank reads this and picks which sessions to try first (Hyprland and niri are the phase's plan; Plasma is the one that keeps every workflow)
- [ ] An experiment per item in section 4, each before the build step that depends on it
- [ ] A decision record on curiosity's desktop once those have run
- [ ] If a desktop of our own: where it lives (a manthan project, its own repo's notebook, or none), and a PaperWM try first to see whether the workflow alone is what is missing
