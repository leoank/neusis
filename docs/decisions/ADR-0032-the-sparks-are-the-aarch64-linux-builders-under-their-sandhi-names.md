# ADR-0032: The LMB sparks are rogue's aarch64-linux builders under their sandhi names; curiosity is no one's

Status: proposed (the choice is Ank's, 2026-12-10; this text awaits their review)
Date: 2026-12-11

## Context
Until now curiosity was the fleet's aarch64-linux builder, with ghost001 as the last resort
(`registry/builders/anklab.nix`). Its board is the same family as the sparks'. There is one
curiosity, and three sparks are idle most of the time.

EXP-20261209-ge7s2z showed that a spark builds for rogue's nix-daemon without root:
- `ssh-ng://kumar@<spark>` with the fleet build key;
- kumar's `authorized_keys` forces that key to the spark's nix daemon on stdio, inside proot
  over the spark's own store (`--force-trusted`, `daemon-trust-override`);
- hello from source took 43 s.

A permanent entry needed a name the root daemon could resolve without lab hostnames in neusis.
Ank deferred that to sandhi (2026-12-09). sandhi now runs on every spark as
`sandhi-lgspark<N>` on leoank, publishing its sshd. rogue, ghost001 and curiosity resolve
`<peer>.leoank.internal` system-wide, through sandhi's TUN. EXP-20261211-htkkp0 showed that:
- builds over that name take the same time as over the lab route;
- sandhi's path is no slower than the lab route from where rogue was;
- the home can write the forced command's wrapper itself.

## Decision
- **The sparks in the registry:** each is a builder entry
  `sandhi-lgspark<N>.leoank.internal`, user `kumar`, `aarch64-linux`, 6 jobs, speedFactor 3,
  `big-parallel` and `benchmark`, its host key from the machine registry, offered to rogue
  only (Ank, 2026-12-11). Builder entries gain an optional `clients` list for that, which
  `build-client` honours. curiosity's entry goes; ghost001 stays last (speedFactor 1).
- **The spark's side:** `neusis.proot-home.buildServer.enable` on every spark.
  - Activation writes `/ssd/kumar/.neusis/bin/nix-daemon-build`, which runs `launcher daemon`:
    nix's daemon on stdio in the swap, trusting its clients, with the spark's substituters
    (the lab cache first).
  - The forced-command line stays hand-written in kumar's `authorized_keys`, which every LMB
    machine shares:
    `restrict,command="/ssd/kumar/.neusis/bin/nix-daemon-build" <fleet key>`.
    A machine without the wrapper (hex, the cluster) runs nothing for that key.

## Consequences
- rogue offloads aarch64-linux builds to three sparks with 18 slots in all, instead of
  curiosity's 8. ghost001 and curiosity keep spirit, oppy and rogue, plus ghost001 for
  curiosity; their aarch64-linux builds stay local.
- A spark's build runs without a sandbox and under ptrace, 1.4-2.3x slower than bare
  (EXP-20261202-paxkzz). Its outputs are not bit-identical to Hydra's. The clients' daemons
  accept them unsigned, as from any builder.
- A builder entry needs sandhi up on both sides. When a spark's sandhi or rogue's TUN is down,
  the connect timeout (10 s) skips that spark.
- Off the lab network, rogue reaches a spark through Tailscale's shared DERP relay at about
  2.5 MB/s. That is about 15 times below either side's own link (EXP-20261211-jrh3xy). Inputs
  only rogue has are slow to send until there is a direct path or a relay of Ank's own.
  `builders-use-substitutes` lets a spark fetch the rest from the lab cache and the public
  ones.
- curiosity's build-server side stays configured but is not offered.
- The spark homes switch with the tick (ADR-0030), so the wrapper reaches every spark with
  canary. rogue's `/etc/nix/machines` changes when it switches (comin).
