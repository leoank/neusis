# ADR-0049: The CLI is a core that dispatches to `neusis-<name>` on `PATH`; a capability owns its extension, and doctor evaluates

Status: accepted (ank, 2026-12-22)
Date: 2026-12-22

## Context
One Go binary holds three tools for three audiences, and about ten shell programs beside it
are commands of the same tool, each installed by whichever module needed it. `doctor` is 937
lines of regular expressions over Nix sources that rediscover what the typed schema knows
(plan §3.3, F15).

## Decision
- `neusis <name>` runs a built-in group, or the executable `neusis-<name>` found on `PATH`, as
  git does. `neusis` alone lists both.
- Commands are grouped by audience: `neusis repo` for someone writing a fleet repository, the
  only part in the download for people without Nix; `neusis machine` for operators;
  extensions named after capabilities for a host's admin.
- A capability's extension lives in its directory and is installed when it is enabled. A unit
  calls the program by its store path, never through the dispatcher.
- `neusis repo doctor` evaluates a list the lib computes and keeps only what Nix cannot know.
- Shell programs stay shell until they outgrow it *(proposed)*.

## Consequences
- What `neusis` offers on a machine is what that machine runs.
- Old command names are not kept (ADR-0038). Released binaries read their templates from
  `main`, so the scaffolds change with a release.
