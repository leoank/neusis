---
id: EXP-20261216-sk2qgz
type: experiment
schema_version: 1
title: "Does the proposed atticd config for spirit work on the lab repo nixpkgs (a32edd7): does it start behind the lab firewall, take a push, and serve a closure another machine substitutes with only the cache key trusted?"
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-16
author: agent:claude
protocols: []
materials: []
tags: [attic, cache, lab]
review: approved
approval: {by: ank, on: 2026-12-23}
found: 'Does the proposed atticd config for spirit work on the lab repo nixpkgs (a32edd7): does it start behind the lab firewall, take a push, and serve a closure another machine substitutes with only the cache key trusted?'
---

## Question
The lab's maintainer will take a PR that runs attic on spirit (ADR-0014). Before sending it:
does the config we would send (`services.atticd`, local storage, zstd, 30-day retention, port
8080 opened only on `tailscale0` in the lab's forced firewall) evaluate and pass atticd's own
config check on the lab repo's nixpkgs (a32edd7), and does the cache do the job end to end:
another machine pushes a closure, and a third substitutes it trusting only the cache's key?

## Hypothesis and predictions
- H1: the lab's spirit evaluates with the change, `tailscale0` gets 8080 and nothing else
  changes in the firewall, and the atticd unit (which runs `atticd --mode check-config` at
  build time) builds. If false: the build fails on the config, or the port is lost under the
  `mkForce` in `server-hardening.nix`.
- H2: in a VM on the same nixpkgs with the same config and a firewall built the same way
  (`interfaces = mkForce { <if>.allowedTCPPorts = [ 8080 ]; }`, nftables), a client pushes a
  two-path closure with a pull/push token, the cache is made public, and a consumer with no
  token substitutes the closure with only the cache's key trusted, and refuses it with
  another key. If false: a step fails.
- Known from [[EXP-20261202-t0spmm]]: attic re-signs with its own key, so the consumer trusts
  the cache's key, not ours.

## Plan
1. Lab clone at `carpenter-shen-lab/neusis` main (ea49d15), branch `ank/attic-cache` with the
   change; eval spirit and build its atticd unit on oppy.
2. A NixOS VM test (cache, client, consumer) on nixpkgs a32edd7, built on oppy.

## Success criteria
H1 and H2 hold with no change to the config. Any change the test forces goes into the PR.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv.


## Conclusion
Draft (agent, 2026-12-16), for Ank to approve. Positive, with one change to the config: the
setup guide's manual secret is replaced by `atticd-secret`, a one-shot that makes
`/var/lib/secrets/atticd.env` on spirit the first time (root-only, never in the store), so the
PR needs no step before the switch and atticd cannot fail on a missing file.

H1 holds: on carpenter-shen-lab/neusis ea49d15, spirit evaluates with the change, `tailscale0`
gains 8080 and nothing else in the firewall moves, and atticd's config check builds. The port
must go in `server-hardening.nix`: its `interfaces` is `mkForce`d, so the guide's
`networking.firewall.interfaces.tailscale0.allowedTCPPorts` elsewhere would have been
dropped. H2 holds: pushed with a pull/push token, the closure is served to a machine with no
token that trusts only `neusis:`, and refused with another key; a scoped CI token cannot make
caches; data and tokens survive restarts. The guide (`docs/attic-cache-setup.md`) is out of
date on the tailnet (`runxi-shen.github` now), the firewall and the secret.
