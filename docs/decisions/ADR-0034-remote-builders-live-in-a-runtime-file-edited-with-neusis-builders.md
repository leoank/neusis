# ADR-0034: A machine's remote builders live in a runtime file, seeded from the registry and edited with `neusis builders`

Status: accepted (ank, 2026-12-23)
Date: 2026-12-18

## Context
build-client turned the builders registry (`registry/builders/anklab.nix`) into
`nix.buildMachines`, so `/etc/nix/machines` was a store file and adding, removing or renaming
a builder took a commit and a switch. The tailnets are being switched (2026-12-18): builders'
names and reachability change under the machines, and ank wants to add and remove builders on
rogue, ghost001 and the others at runtime.

Nix reads `builders = @<file>` in its build hook on every build, splits on newlines and `;`,
skips a missing file, and takes a line's eighth column (the host's public key, base64) in
place of known_hosts (EXP-20261218-g76ptd, on rogue).

Alternatives considered:
- **Declared list plus a runtime file of extras** (`@/etc/nix/machines;@<file>`): a declared
  builder could not be removed without a switch, which is the case that matters when a tailnet
  goes away.
- **Edit by hand only**: the machines format has eight positional columns and a base64 key;
  easy to get wrong as root.
- **A shell script** instead of the Go CLI: less code, no tests, and the CLI is already on
  every machine.

## Decision
- `neusis.services.build-client.runtimeFile` (null by default): the builders go to that file
  (`builders = @<file>`), not `nix.buildMachines`. The first activation seeds it from the
  module's builders, also kept as `/etc/nix/builders.default`; a switch never overwrites it.
  The distributed-builds feature sets `/etc/nix/builders`, so rogue and ghost001 get it
  (curiosity turns build-client off and keeps its builds local).
- Seeded lines leave the host-key column empty: the registry's keys stay pinned in known_hosts.
  `neusis builders add` writes the key into the line (`--host-key`, or ssh-keyscan's first
  answer), so a builder added at runtime needs nothing in known_hosts.
- The ssh connect timeout and keepalives move to the daemon's `NIX_SSHOPTS` as well, since
  builders added at runtime have no `Host` block in ssh_config.
- `neusis builders list|add|rm|reset` edits the file, re-running the write through sudo when
  the file is root's; `reset` copies the seed back.

## Consequences
- A builder change applies to the next build, with no switch and no daemon restart.
- The registry no longer describes what a machine uses after it has been edited; `list` does,
  and `reset` returns to the registry. A registry change reaches a machine only through `reset`
  (or when the file is missing).
- Turning it on changes the daemon's environment once (`NIX_SSHOPTS`), which restarts
  nix-daemon on the first switch.
