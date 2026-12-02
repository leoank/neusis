---
id: AGS-20261202-gj1632
type: agent_session
schema_version: 1
title: "deskflow home module: rogue server, curiosity client over the tailnet, named layouts switched at runtime"
model: "claude-opus-5-5"
harness: claude-code
session_id: 78c332c9-69f2-4270-a6d0-72b7488dc262
host: rogue
started: 2026-12-02T15:04+00:00
finished: null
created_entities: [EXP-20261202-gzgcaw, RUN-20261202-gzgcdc]
edited_entities: []
outcome: pending          # done | failed | aborted | pending
created: 2026-12-02
author: agent:claude
---

## Task
Ank asked for a deskflow home-manager module: rogue the server, curiosity a client over the
mesh, and layouts (office, college) switched at runtime without a rebuild, like the
tailscale profiles.

## What happened
- Read Deskflow 1.27's source: `deskflow-core server|client -s <settings>`; tls/ beside the
  settings file; fingerprints are v2:sha256 of the DER certificate (checked against rogue's);
  GNOME's portal restore token goes to a separate state file, so the settings can be
  read-only links; only the GUI makes certificates.
- homeModules/deskflow.nix: profiles written to ~/.config/deskflow/profiles/<name>, the
  active one a symlink kept across rebuilds; deskflow-switch (status, <layout>, fingerprint);
  launchd agent from the cask's app on macOS, systemd user service in the graphical session
  on Linux; certificate made on first activation; restart on rebuild only if the active
  layout changed.
- Surprise, caught by running the generated config on rogue (port 24899): 1.27 ignores a
  layout's `screens` section and takes the screens from `[computer_<name>]` settings groups
  (where aliases live too). Fixed; the core then loads the config and stops only at
  Accessibility, as expected from a terminal.
- users/ank/services/deskflow.nix: rogue serves with the GUI's certificate (its fingerprint,
  which the lab machines trust) and the GUI's three trusted clients; office layout from the
  GUI's, curiosity aliased as bbaum-pc-7; college with curiosity on the right (a guess).
- [[EXP-20261202-gzgcaw]] planned for after curiosity's install. T0 369/369 on both sets.
