---
id: AGS-20261214-rv4sax
type: agent_session
schema_version: 1
title: sandhi's anklab-iroh backend on rogue, ghost001 and karkinos, its relay on ghost001 at sandhi-iroh.leoank.me, and ghost001's public address out of the repo
model: claude-opus-5-5
harness: claude-code
session_id: 7331c2dd-e734-4411-a648-31837e8a8ebf
host: rogue
started: 2026-12-14T22:37+00:00
finished: 2026-12-14T22:37+00:00
created_entities: []
edited_entities: []
outcome: done             # done | failed | aborted | pending
created: 2026-12-14
author: agent:claude
---

## Task
The owner (2026-12-14): sandhi's iroh backend (sandhi PHS-20261211-rneebv, ADR-0014) on the
fleet, with its relay on ghost001 at sandhi-iroh.leoank.me by a certificate of its own, the
backend named anklab-iroh; and ghost001's public address kept out of the codebase.

## What happened
- The owner made each machine's key with `EDITOR="sandhi key new" agenix edit` and read the
  ids back through `agenix view | sandhi key id -`; the roster is those ids.
- anklab-iroh on rogue, ghost001 and karkinos (`ank.host.sandhiIroh`), ssh and mosh
  published; `<peer>.anklab-iroh.internal` routed on rogue and ghost001 only.
- The relay: sandhi's `nixosModules.sandhi-relay` on ghost001, TCP 443 and UDP 7842 open in
  oci-anklab, which overrides 15a82b1's "nothing public but ssh and tailscale" by the owner's
  choice. Its DNS-only record is a new `cloudflare-records` terranix module whose content is
  a sensitive variable (`TF_VAR_ghost001_public_ip`), so the address is never in the repo; the
  one place it was (docs/cloud-terranix-progress.md) no longer has it; history left alone.
- T0 444/444 on darwin and x86_64-linux. The rekey, tf.env, both applies and the switches are
  the owner's.
