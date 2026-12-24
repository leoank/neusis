---
id: AGS-20261224-2d6zsy
type: agent_session
schema_version: 1
title: Merge phase 6, fix move-pins.sh and release the CLI
model: ""
harness: claude-code
session_id: e14b3376-8f32-4dd9-9b95-762b19305847
host: rogue
started: 2026-12-24T02:11+00:00
active: 2026-12-24T02:11+00:00              # last activity; `yajna log` moves it (ADR-0057)
finished: 2026-12-24T02:20+00:00
created_entities: []
edited_entities: [PHS-20261223-0gv01t]
outcome: done             # done | failed | aborted | pending
created: 2026-12-24
author: agent:claude-neusis-cleanup-cli
---

## Task
Ank approved phase 6 (REV-20261223-emmvjs) and asked for the rest: fix `move-pins.sh`, merge into
`main`, push it and `gh-pages`, and tag the CLI's first release. Not to try rogue's build again.

## What happened
- `move-pins.sh` looked for a release branch with `| grep -q` under pipefail, as `neusis ts switch`
  did. Against GitHub's lists of today it does not fail; with a stubbed `git ls-remote` that is slow
  to finish, it waited for a branch that was there. Now grep reads the whole list; a branch that is
  not there is still waited for.
- Merged as af32941 and pushed with `gh-pages`; the tag `v0.2.0` published the CLI's first release,
  and `cli/install.sh` installs it.
- The gates' outputs do reach the caller when one of their jobs failed, which nobody had seen yet:
  the promotion had `BUILT: rogue` and held canary for the tests that failed.
- Those failed on Codeberg's 504s: the bootvine input, in every evaluation of the fleet, and in
  `vm-packages` leap.nvim. At Ank's word curiosity takes bootvine from nixpkgs (unstable, 0.2.0) and
  the input is gone. Checked in VMs: nixpkgs' own test, and one made for this that types a LUKS
  passphrase at bootvine's prompt, wrong and then right.
- Open: leap.nvim and nvim-dap-python are still cloned from Codeberg in CI. nixpkgs' cache has
  neither the plugins nor their sources.
