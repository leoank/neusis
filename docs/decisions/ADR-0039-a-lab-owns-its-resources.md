# ADR-0039: A lab owns its machines, access, deploy groups, signers, builders, tailnets and secrets, under `flake.neusis.labs`

Status: accepted (ank, 2026-12-22)
Date: 2026-12-22
Supersedes: the registry part of ADR-0003

## Context
The registry is sorted by kind, with the lab as a leaf. A machine is defined in one place,
listed again in the machine registry and again in a deploy group, and its facts are typed a
third time in the builders registry. The name `anklab` is written into features, workflows
and the CLI, and three user registries are used by nothing (plan §3.3, F4).

The alternative was one lab holding everything Ank manages. anklab, cslab and lmb differ in
who manages the systems and who has access, so they are three labs.

## Decision
- `flake.neusis.labs.<lab>` holds the lab's machines, access, deploy groups, signers,
  tailnets, build keys, secrets and notification settings (plan §4.2).
- A machine is stated once: NixOS or darwin by its `system`, home-only by `manage`, a
  builder by its `builder` entry, a member of a deploy group by naming it.
- `flake.neusis.machines` is derived and read-only. Hostnames are unique across labs.
- Deploy branches are `deploy/<lab>/<group>`. While the fleet is in neusis its groups keep
  `deploy/<group>`; the names change at the cutover.
- A user belongs to no lab; labs give access by name.
- A lab has a field only when a module reads it.

## Consequences
- The machine, user, builder, signer and deploy-group registries go.
- Two labs can have a deploy group of the same name, so what the promotion tool keys by
  group has to be keyed by lab and group.
