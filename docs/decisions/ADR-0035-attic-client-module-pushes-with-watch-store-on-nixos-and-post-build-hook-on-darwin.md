# ADR-0035: An attic client module uses the lab's attic on spirit and pushes with watch-store on NixOS and a post-build-hook on darwin

Status: accepted (ank, 2026-12-23)
Date: 2026-12-18
Supersedes in part: [ADR-0014](ADR-0014-attic-cache-on-spirit.md) (who signs, and that the lab's
machines share through attic)

## Context
ADR-0014 put the fleet's cache on spirit with attic and had CI sign paths with a neusis key.
The lab's PR (carpenter-shen-lab/neusis#15) now runs harmonia on oppy, spirit and karkinos so
the lab's machines share builds with no push, and attic on spirit for builds pushed from
outside the lab: ank's machines and CI, with per-user tokens (admins can create caches and
push to any, EXP-20261218-g6qqgr). Attic re-signs every path it serves with the cache's own
key (EXP-20261216-sk2qgz), so a key of ours on the paths is not what clients check.

Pushing a machine's builds: `attic watch-store` pushes every new store path on NixOS
(EXP-20261217-06e0c1) but pushed nothing on rogue: it reacts to `<path>.lock` files leaving
/nix/store, and none appear there on macOS (EXP-20261218-gj3pqx). Nix's `post-build-hook`
running `attic push` worked on rogue.

## Decision
- `agnosticModules/attic.nix`, `neusis.services.attic`: the cache (`endpoint`, `cache`,
  `publicKey`) as a substituter, with `fallback` and a 5 s connect timeout (an unreachable
  cache costs about 30 s per nix command, EXP-20261218-ft2vw8).
- `push.enable` with a token file: on NixOS an `attic-watch-store` service, on darwin a
  post-build-hook that starts `attic push` of the build's outputs in the background and
  returns, so builds don't wait for uploads and a failed push fails no build. The client's
  config is a store file naming the token file; nothing runs `attic login`.
- Off everywhere until the lab's cache is deployed and its public key exists; ank turns it on
  per machine.

## Consequences
- Clients trust attic's key, which lives on spirit (agenix in the lab repo): spirit's
  operators can sign what neusis machines accept from the cache.
- darwin pushes only what it built (locally or on a builder), never what it substituted;
  NixOS pushes every new path, filtered by attic against cache.nixos.org's key.
- Tokens are per user from the lab's generator; ank's own goes into neusis's agenix when push
  is turned on.
