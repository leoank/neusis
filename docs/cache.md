# Binary caches: harmonia on the lab machines, attic on spirit

**Status:** nothing is deployed yet. See [Current status](#current-status-2026-12-22). The
decisions are [ADR-0014](decisions/ADR-0014-attic-cache-on-spirit.md),
[ADR-0035](decisions/ADR-0035-attic-client-module-pushes-with-watch-store-on-nixos-and-post-build-hook-on-darwin.md)
and [ADR-0036](decisions/ADR-0036-lab-machines-share-builds-through-harmonia-and-attic-on-spirit-takes-pushes-from-outside.md).
This page explains how the pieces fit, why each one is built the way it is, and how to run
them.

It replaces the setup ask in [attic-cache-setup.md](history/attic-cache-setup.md), which is kept for
history. The LMB machines share builds through a separate file cache, described in
[ADR-0025](decisions/ADR-0025-lmb-machines-share-builds-through-a-signed-file-cache-on-ceph.md)
and [ADR-0027](decisions/ADR-0027-lmb-nix-file-cache-moves-to-flash.md) and not covered here.

## Current status (2026-12-22)

| Piece | Where | State |
|---|---|---|
| harmonia on oppy, spirit and karkinos | lab PR #15 | written; tested in a NixOS VM test with the three machines (EXP-20261218-e7thr5); not deployed |
| atticd and the `attic-cache` one-shot on spirit | lab PR #15 | written; tested (EXP-20261216-sk2qgz, EXP-20261218-e7thr5); not deployed |
| Firewall: 5000 everywhere, 8080 on spirit | lab PR #15 | written; evaluated |
| `scripts/cache-secrets.sh` and the recipients | lab PR #15 | written; exercised in EXP-20261217-06e0c1 and EXP-20261218-g6qqgr |
| The secrets themselves (`.age`) and `*-signing-key.pub` | lab PR #15 | **not generated.** Until they are committed, the lab machines don't evaluate (`cache.nix` reads the `.pub` files) |
| PR #15 | carpenter-shen-lab/neusis | draft, 4 commits, up to date with the lab's main, no reviews, no CI checks |
| `neusis.services.attic` (read, push) | neusis `agnosticModules/attic.nix` | merged (add7a3b), unit-tested in T0; **turned on on no machine** |
| darwin push via post-build-hook | neusis | worked on rogue against a test atticd (EXP-20261218-gj3pqx); nothing configured now |
| NixOS push via watch-store | neusis | worked on the lab machines in a test (EXP-20261217-06e0c1); not used anywhere |
| CI pushing to attic | neusis CI | not started (auto-updates M7); CI reads only cache.nixos.org and numtide's cache today |
| Experiment conclusions, ADR-0035, ADR-0036 | notebook, `docs/decisions/` | drafts awaiting ank's sign-off |

So today no machine reads from or pushes to either cache. Every Nix machine still builds or
downloads from the public caches as before.

## Why

- **The lab machines rebuild each other's work.** oppy, spirit and karkinos are shared by the
  carpenter and runxi labs. Each has its own `/nix/store`, so a path one user built on oppy
  was built again on spirit.
- **Builds made outside the lab could not be shared.** ank's machines (rogue, ghost001,
  curiosity) and CI build the same closures again and again. CI builds every system for
  auto-updates (ADR-0012), and the hosts then build or download it all a second time. A
  cache that those builds are pushed to removes the second copy of the work.
- **The cache must not ask much of machines ank doesn't run.** Everything lives in the lab's
  repo as plain NixOS config and agenix secrets. No setup step happens by hand on a lab
  machine, and a cache that is down must never fail a build.

## The picture

```mermaid
flowchart LR
  subgraph lab["lab machines (carpenter-shen-lab/neusis)"]
    oppy["oppy<br/>harmonia :5000"]
    spirit["spirit<br/>harmonia :5000<br/>atticd :8080, cache neusis"]
    karkinos["karkinos<br/>harmonia :5000"]
  end
  oppy <-- "substitute, key neusis-harmonia" --> spirit
  spirit <--> karkinos
  oppy <--> karkinos
  rogue["rogue (darwin)"] -- "post-build-hook: attic push" --> spirit
  nixos["ghost001, curiosity (NixOS)"] -- "attic watch-store" --> spirit
  ci["CI (planned)"] -. "attic push" .-> spirit
  spirit -- "substitute, key neusis (attic)" --> rogue
  spirit --> nixos
  spirit -- "also a substituter of the lab machines" --> oppy
```

The arrows from ank's machines and CI are what happens once push is turned on; today it is
on nowhere (see *Current status*). There are two caches. Each has its own signing key.

| | harmonia (every lab machine) | attic (spirit) |
|---|---|---|
| Serves | that machine's own `/nix/store` | a separate store of pushed paths |
| Gets paths by | being built there, with no push step | `attic push` / `watch-store` with a token |
| Used by | the other lab machines | the lab machines, ank's machines and CI |
| Signing key | `neusis-harmonia`, shared by the three | `neusis`, attic's own |
| Port (tailnet only) | 5000 | 8080 |
| Retention | the machine's own GC | 30 days since the last push |
| Nix priority | 50 | 41 (cache.nixos.org is 40) |

## Lab side (carpenter-shen-lab/neusis#15)

| File | What it does |
|---|---|
| `machines/common/cache.nix` | harmonia on every lab machine, and the substituters and keys |
| `machines/spirit/attic.nix` | atticd and the one-shot that creates the `neusis` cache |
| `machines/common/server-hardening.nix` | opens 5000 on `tailscale0` everywhere, and 8080 on spirit |
| `secrets/cache.nix`, `secrets/cache-users.nix` | who can decrypt each cache secret |
| `scripts/cache-secrets.sh` | makes every key and token beforehand, encrypted with age |

### Sharing between lab machines (harmonia)

`cache.nix` turns on the nixpkgs harmonia module
(`services.harmonia.cache.{enable,signKeyPaths}`). It signs with the agenix secret
`harmonia-signing-key`, which every machine can decrypt.

Each machine lists the other two as substituters, `http://<peer>:5000`. It lists attic as
well: `http://127.0.0.1:8080/neusis` on spirit, `http://spirit:8080/neusis` elsewhere. It
trusts both public keys, which are read from `machines/common/*-signing-key.pub`. A build by
any user on any of the three machines is then available to the other two with no push, no
token and no second copy (EXP-20261218-e7thr5).

- **Peers are named by tailnet name.** The list is the tailnet names minus
  `config.neusis.tailscale.hostName`, not `networking.hostName`. karkinos's hostname is
  `GPFDA-11A`, so filtering on the hostname made karkinos list itself as a peer.
- **`fallback = true; connect-timeout = 5`.** Without these, an unreachable cache failed the
  build outright (EXP-20261217-06e0c1).

### attic on spirit

`spirit/attic.nix` runs nixpkgs's `services.atticd` with:
- SQLite plus local storage;
- zstd compression;
- garbage collection every 12 h, with a 30-day retention.

`ATTIC_SERVER_TOKEN_RS256_SECRET_BASE64` comes from the agenix file `spirit/atticd.env`.

The `attic-cache` one-shot runs after atticd starts. It mints a ten-minute token that can only
create `neusis`. If the cache doesn't exist yet, it creates it through the API with:
- the pre-generated signing keypair (`common/attic-signing-key`);
- `is_public: true`, so reading needs no token;
- priority 41;
- `upstream_cache_key_names = [ "cache.nixos.org-1" ]`, so pushes skip paths cache.nixos.org
  already signed.

Because the cache is made from a key in the repo, its public key is known before spirit is
ever switched, and clients can be configured in the same PR (EXP-20261216-sk2qgz). The
one-shot replaces the setup guide's manual `openssl` and `attic cache create` steps.

**The firewall ports go in `server-hardening.nix`.** That file `mkForce`s
`networking.firewall.interfaces`, so a port opened anywhere else (as the old setup guide did)
is silently dropped.

### Secrets and tokens

| Secret | Readable by |
|---|---|
| `spirit/atticd.env.age` (attic's token key) | the lab's users and spirit |
| `common/attic-signing-key.age` | the lab's users and spirit |
| `common/harmonia-signing-key.age` | the lab's users and every machine |
| `attic/users/<user>.age` (that user's attic token) | that user's own keys only |

`secrets/cache-users.nix` reads the lab's user files (`users/cslab*.nix`). It gives the user
names, the admins and each user's keys.

`scripts/cache-secrets.sh` builds every secret on the operator's machine and encrypts it with
`age` to the recipients in `secrets/secrets.nix`. It doesn't use `agenix -e`, which on macOS
cannot be fed from a pipe (EXP-20261217-06e0c1).
- **First run:** makes the harmonia keypair (`neusis-harmonia`), atticd's RSA key, attic's
  keypair (`neusis`) and one token per user. It writes the two `.pub` files into
  `machines/common/`.
- **Later runs:** keep the keys and mint tokens only for new users, decrypting atticd's key
  with the operator's agenix identity. They delete the tokens of users who left.
- **`--rotate`:** new keys and tokens for everything; every old token stops working.
- **`--plain DIR`:** writes everything unencrypted, for tests.
- **Token rights:**
  - Admins get `--pull '*' --push '*' --create-cache '*'`: they can make new caches, public
    or private, and push to any of them.
  - Everyone else gets `--pull neusis --push neusis` (EXP-20261218-g6qqgr).
- **Expiry:** tokens last a year (`ATTIC_TOKEN_VALIDITY`).
- **Changing a user's rights** (made an admin, say): delete their `.age` and run the script
  again.

No machine has a push token: the lab machines share through harmonia, so nothing there pushes
to attic on its own. A lab user who wants a path in attic (to reach ank's machines, say) runs
`attic push neusis <path>` with their own token, after `attic login` once.

## neusis side: `neusis.services.attic`

`modules/agnosticModules/attic.nix`, exported as `nixosModules.attic` and
`darwinModules.attic`:

```nix
neusis.services.attic = {
  enable = true;
  endpoint = "http://spirit:8080";
  # cache = "neusis";                      # the default
  publicKey = "neusis:…";                  # machines/common/attic-signing-key.pub in the lab repo
  push = {
    enable = true;
    tokenFile = config.age.secrets.atticToken.path;
  };
};
```

**Reading.** The module adds `<endpoint>/<cache>` to `substituters` and the key to
`trusted-public-keys`. It also sets `fallback` and `connect-timeout = 5` with `mkDefault`.

**Pushing.** The client config is a store file, `attic/config.toml`, that names the token
file through `token-file` and is passed in `XDG_CONFIG_HOME`. Nothing runs `attic login`, and
the token never enters the store.

- **NixOS:** a `attic-watch-store` systemd service. It pushes every new store path, and attic
  drops the ones cache.nixos.org already signed.
- **darwin:** `nix.settings.post-build-hook`. After each build, the daemon hands the outputs to
  `attic push`.
  - The push runs in the background, logging to `/var/log/neusis-attic-push.log`.
  - Builds return in 2–3 s, and a 27 MB output reached the cache about 1 s later.
  - With attic down, the build still succeeds.
  - It pushes only what the Mac built (locally or on a remote builder), never what it
    substituted.

`watch-store` doesn't work on macOS. It waits for the `<path>.lock` files Nix removes from
`/nix/store` when a path is finished, and on rogue none ever appear. In the experiment it
pushed nothing (EXP-20261218-gj3pqx).

**Turning it on for a machine** (rogue first) once the lab PR is deployed:
1. Copy your token from the lab's `secrets/attic/users/ank.age` into neusis's agenix
   (`agenix edit`, then `agenix rekey`).
2. Point `push.tokenFile` at it.
3. Set `publicKey` to the lab's `attic-signing-key.pub`.

Only the opt-in is per machine. Nothing is turned on through shared defaults.

## Trust

- **Which key clients trust.** attic re-signs every path it serves with the cache's key.
  Signatures already on a pushed path are not what clients check (EXP-20261216-sk2qgz), so CI
  signing with a neusis key (ADR-0014's plan) would add nothing. Clients trust attic's key
  instead.
- **Who is in the trust base.** The attic key is an agenix secret readable by the lab's
  users and spirit. So spirit's root and the lab's users can sign what ank's machines accept
  from the cache.
- **Separate keys keep trust apart.** ank's machines trust attic's key, not harmonia's. They
  never substitute from a lab machine's store directly, and a lab machine can't forge a path
  for them.

## When something is down

Nix tries each substituter in priority order. With `fallback`, it disables a cache that fails
for 60 s, within that one command (EXP-20261218-ft2vw8):

| Situation | Cost |
|---|---|
| atticd stopped, spirit up | about 9 s per nix command that queries caches |
| spirit or a lab peer unreachable | about 30–34 s per nix command that queries caches; spirit down costs about a minute, since it serves two URLs |
| every path already in the local store | nothing: no cache is queried |
| cache down during a darwin push | the build succeeds; the push fails in the log |

The cost is per command, not per path. Each new command pays it again.

## Decisions and what they rest on

| Decision | Why | Evidence |
|---|---|---|
| attic, on spirit, over the tailnet | fully self-hosted and inside the tailnet; the alternatives were tied to a shared store's GC, paid, or CI-only | ADR-0014 |
| harmonia on every lab machine for sharing inside the lab | no push step, no tokens, no second copy | ADR-0036, EXP-20261218-e7thr5 |
| attic only for builds from outside the lab | ank's machines and CI need a cache that can be pushed to | ADR-0036 |
| every secret pre-generated by a script, encrypted to agenix recipients | nothing by hand on spirit; public keys known before deploy | ADR-0036, EXP-20261216-sk2qgz, EXP-20261217-06e0c1 |
| cache created by a one-shot from a repo key | idempotent; survives a wiped atticd state with the same key | ADR-0036, EXP-20261216-sk2qgz |
| per-user tokens; admins `*` with create | lab admins run their own caches; regular users can't touch others' | ADR-0036, EXP-20261218-g6qqgr |
| `fallback`, 5 s connect timeout | a down cache must not fail builds | EXP-20261217-06e0c1, EXP-20261218-ft2vw8 |
| peers by tailnet name | hostnames differ from tailnet names (karkinos) | EXP-20261218-e7thr5 |
| no watch-store in the lab PR | harmonia already shares the lab's builds | ADR-0036 |
| darwin pushes with post-build-hook, NixOS with watch-store | watch-store never fires on macOS | ADR-0035, EXP-20261218-gj3pqx |
| hook pushes in the background | a slow or down cache must not slow or fail builds | ADR-0035 |
| clients trust attic's key, not a CI key | attic re-signs everything it serves | ADR-0035, EXP-20261216-sk2qgz |

Rejected along the way:
- **The setup guide's manual steps** (an admin runs `openssl` and mints tokens by hand): every
  secret now comes from the script.
- **One machine push token for the lab:** harmonia made it unnecessary.
- **`agenix -e` from a script:** it fails on macOS.
- **The cache options of ADR-0014:** niks3 with R2, Cachix, FlakeHub, magic-nix-cache, and a
  Cloudflare tunnel.

## Operating

| Task | How |
|---|---|
| Add a lab user | add their `users/cslab*.nix`, run `scripts/cache-secrets.sh`, commit the new `.age` |
| Make someone an admin | add them to the admins in `secrets/cache-users.nix`, delete their `attic/users/<name>.age`, run the script |
| Rotate everything | `scripts/cache-secrets.sh --rotate`, commit, switch spirit and the machines |
| Check the cache | `attic cache info neusis` (needs a token), or `curl http://spirit:8080/neusis/nix-cache-info` |
| atticd logs | `journalctl -u atticd -u attic-cache` on spirit |
| harmonia logs | `journalctl -u 'harmonia*'` on any lab machine |
| darwin push log | `/var/log/neusis-attic-push.log` |
| Disk | `du -sh /var/lib/private/atticd` on spirit; retention per cache with `attic cache configure` |

## Next steps, in order

- [ ] ank runs `scripts/cache-secrets.sh` in the lab repo (it needs his agenix identity and
      prints the two public keys) and commits the `.age` and `.pub` files to PR #15.
- [ ] Mark the PR ready; the lab's admins review, merge and switch oppy, spirit and karkinos.
      Then check: `curl http://spirit:8080/neusis/nix-cache-info` and
      `curl http://oppy:5000/nix-cache-info` from the tailnet.
- [ ] Turn on `neusis.services.attic` for rogue, then the other machines.
- [ ] CI pushes its builds (auto-updates M7, `auto-update-spec.md` §8): an ephemeral tailnet
      node and a push token as a repo secret.
- [ ] Then build curiosity in CI (ank, 2026-12-22): drop it from `notInCi`
      (`registry/deploy-groups/anklab.nix`), superseding ADR-0029. Its N1X kernel is too slow
      for the hosted runners, so curiosity or a spark builds and pushes it, and CI downloads it.
- [ ] Sign-off on the draft conclusions of the experiments above, and on ADR-0035 and
      ADR-0036.
