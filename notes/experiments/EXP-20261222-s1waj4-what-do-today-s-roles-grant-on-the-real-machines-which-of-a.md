---
id: EXP-20261222-s1waj4
type: experiment
schema_version: 1
title: "What do today's roles grant on the real machines: which of a role's groups exist there, what does darwin get, and what happens when two registries give one user different roles?"
asks: "What do today's roles grant on the real machines: which of a role's groups exist there, what does darwin get, and what happens when two registries give one user different roles?"                # what it asks; with found:, its line in lists
found: "A role is a fixed list of 8 groups of which a machine has 2 or 3; darwin gets nothing from a role; two roles for one user merge silently, and a locked account that is also an admin keeps wheel"
project: PRJ-0001
status: concluded
outcome: positive
influenced_by: []
created: 2026-12-22
author: agent:claude
protocols: []
materials: []
tags: []
review: approved
approval: {by: ank, on: 2026-12-23, in: REV-20261222-rg6ej3}
---

## Question
Roles are four fixed names, each a hardcoded list of Linux groups
(`roleSpecs` in `modules/lib/neusisOS.nix`), applied to every machine whether or not the
machine has those groups. The plan is to replace them with an access model. Before
designing it: what do the roles do today on the machines that exist?

## Hypothesis and predictions
H1: most of a role's groups do not exist on the fleet's NixOS machines, and NixOS drops
an undeclared group without a word. If true we expect `users.users.ank.extraGroups` on
ghost001 and curiosity to name eight groups of which only a few are in `users.groups`,
and the machines to evaluate regardless. If false we expect an evaluation error or all
groups declared.

H2: on darwin a role changes nothing but the account's existence: rogue's `ank` has no
group membership from being an admin.

H3: when two registries on one machine give a user different roles, the result is the
union of both roles' groups with no error or warning. If false we expect an evaluation
error naming the conflict.

## Plan
1. Evaluate, for ghost001 and curiosity: the role's groups on `ank`, the declared groups,
   their intersection. For rogue: what the account module sets.
2. Evaluate the fixture machine through `mkNeusisOSModules` with one user as admin in one
   registry and as guest in another.

## Success criteria
For each NixOS machine, the count and names of role groups that exist and that do not;
for rogue, the attributes the role set; for the double assignment, the resulting groups
or the error.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude, 2026-12-22, resting on [[RUN-20261222-s1waew]].

H1 holds. `ank` as admin is given eight groups on both NixOS machines. ghost001 declares
two of them (`wheel`, `input`); `networkmanager`, `libvirtd`, `qemu-libvirtd`, `podman`,
`docker` and `ipmiusers` do not exist there. curiosity declares three. Both machines
evaluate; NixOS ignores the rest.

H2 holds. On rogue the admin role contributes the account's description, home and
authorized keys and nothing else: `ank` is not among nix-darwin's known users, no group
names him, and his nix trust comes from the `nix-settings` feature (`@admin` and the
primary user), not from the role.

H3 holds, with a twist. Admin in one registry and guest in another gives admin's groups
and no message. Admin and locked gives admin's groups (including `wheel`), the password
`!`, and fails only because the two roles define different
shells; had they agreed on the shell, a locked account would hold `wheel` silently.

What it means for the project: the role layer names permissions it cannot grant, has no
notion of where a role applies below a registry, does nothing on darwin, and detects a
contradiction by accident. The access model in the plan addresses each: a permission
means something only where a module declares it, a binding names its machines, and a
forbid is a rule, not a second role.
