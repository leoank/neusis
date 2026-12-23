# ADR-0036: The lab machines share builds through harmonia, attic on spirit takes pushes from outside, and every cache secret is made beforehand by a script

Status: accepted (ank, 2026-12-23)
Date: 2026-12-18 (recorded 2026-12-22)
Supersedes in part: [ADR-0014](ADR-0014-attic-cache-on-spirit.md) (the setup steps on spirit
and the two hand-minted tokens)
Related: [ADR-0035](ADR-0035-attic-client-module-pushes-with-watch-store-on-nixos-and-post-build-hook-on-darwin.md)
(the neusis client), [docs/cache.md](../cache.md) (how it all works)

## Context
ADR-0014 put an attic cache on spirit for CI and ank's machines. The lab admin was to set it up
by hand, following `attic-cache-setup.md`: make atticd's key with `openssl`, mint two tokens,
create the cache. The PR that adds it to the lab's repo (carpenter-shen-lab/neusis#15) is used
by the carpenter and runxi labs on oppy, spirit and karkinos. Those three machines also rebuild
each other's paths, since each has its own store.

What the experiments found:
- **Doing setup by hand is avoidable.** A script can make every key and token beforehand and
  encrypt them to the lab's agenix recipients. A one-shot on spirit can then create the cache
  from a key in the repo, so the public key is known before the deploy
  (EXP-20261216-sk2qgz, EXP-20261217-06e0c1).
- **watch-store and harmonia both share every user's builds inside the lab.**
  `attic watch-store` on each lab machine shares them, but needs a machine push token and a
  second copy in attic (EXP-20261217-06e0c1). harmonia on each machine serves its store as it
  is, with no push and no token (EXP-20261218-e7thr5).
- **A down cache only costs time.** With `fallback` and a 5 s connect timeout, an unreachable
  peer costs about 30 s once per nix command, not per path (EXP-20261218-ft2vw8).
- **attic's token scopes are enough for admins.** `--create-cache '*'` lets an admin's token
  create caches and push to any of them (EXP-20261218-g6qqgr).

## Decision
- **harmonia on every lab machine.** Each serves its store on `tailscale0:5000`, signed with
  one shared key (`neusis-harmonia`). Each lists the other two as substituters, named by
  tailnet name (`neusis.tailscale.hostName`), not by hostname.
- **attic on spirit only for builds from outside the lab.** It takes builds pushed from ank's
  machines and from CI. Its `neusis` cache is public-read, signed by its own key (`neusis`),
  and created by the `attic-cache` one-shot from that pre-generated key, with cache.nixos.org's
  key as upstream. The lab machines list it as a substituter too.
- **No machine push token and no watch-store in the lab.** harmonia already shares the lab's
  builds.
- **Every secret from `scripts/cache-secrets.sh`, encrypted with `age`.** The script uses the
  recipients in `secrets/secrets.nix`, because `agenix -e` can't be scripted on macOS. It makes:
  - harmonia's key;
  - atticd's token key;
  - attic's signing key;
  - one attic token per lab user, readable only by that user.
- **Two levels of token rights.** Admins get pull, push and create on `*`. Everyone else gets
  pull and push on `neusis`. Tokens last a year. Rerunning the script adds missing users and
  removes departed ones, and `--rotate` replaces everything.
- **Every lab machine sets `fallback = true` and `connect-timeout = 5`.**

## Consequences
- **Nothing by hand on spirit.** The lab admin merges and switches, and the operator who ran
  the script commits its output. `attic-cache-setup.md` is history.
- **Separate trust.** ank's machines trust attic's key only. The lab machines trust both keys.
  A lab machine can't sign for ank's machines, but spirit's root and the lab's users can,
  through attic's key.
- **What reaches attic.** Builds made on a lab machine don't reach attic unless a user pushes
  them with their token. Lab users who want their builds on ank's machines have to push.
- **Downtime.** A lab machine that is down costs the others about 30 s per nix command that
  queries caches. spirit down costs about a minute, since it serves two URLs.
- **Token upkeep.** Adding a user means rerunning the script and committing. Making someone an
  admin means deleting their token first.
