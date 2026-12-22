---
id: AGS-20261222-qh4k6s
type: agent_session
schema_version: 1
title: Critical review of the neusis codebase and docs; write an implementation doc for a cleanup (layout, registry-by-lab, features/agnostic modules, lib)
model: claude-fable-5-2
harness: claude-code
session_id: b8862d7e-75ed-492a-8642-ec08f9fa4294
host: rogue
started: 2026-12-22T21:25+00:00
active: 2026-12-22T22:05+00:00
finished: 2026-12-22T22:22+00:00
created_entities: [EXP-20261222-qkqyyn, RUN-20261222-qkxwx3, EXP-20261222-qmvy51, RUN-20261222-qn161j, EXP-20261222-r735pr, RUN-20261222-r7351n, REV-20261222-rg6ej3]
edited_entities: []
outcome: done          # done | failed | aborted | pending
created: 2026-12-22
author: agent:claude
---

## Task
Ank asked (prompt kept in `docs/cleanup.md`) for a critical review of neusis as it stands: what still makes sense, what does not, whether the dendritic layout, the folders, `features/` and `agnosticModules/` earn their place, and why the registry is not namespaced by lab. No implementation: the output is an implementation doc for another agent, with experiments where the plan rests on an unchecked assumption, and questions to Ank where a decision is his.

## What happened
Read the core myself (`lib/`, `registry/`, `features/`, `agnosticModules/`, `machines/`,
`users/ank`, the layout ADRs) and had four read-only audits done by subagents: docs
against code, the home-manager layer, the consumer surface and tooling, and
`old_modules/`. Three experiments, pages before probes:

- [[EXP-20261222-qkqyyn]]: a module can read `_class` and choose its imports on NixOS,
  nix-darwin and home-manager 26.11.
- [[EXP-20261222-qmvy51]]: the flake's source path reaches no host, so equal `drvPath`s
  between two exported trees prove a refactor step; `oracle.py` beside its run does it
  in about a minute. My prediction that the source leaks was wrong.
- [[EXP-20261222-r735pr]]: every neusis system module can be imported with no effect on
  NixOS; found `tailscale` acting on darwin without enable, agenix-rekey asserting on
  import, home `secrets` on by default, umbrellas clashing with their exported tools.

Asked Ank in three rounds; his decisions are D1 to D12 in `docs/cleanup-plan.md` (the
fleet leaves for a private `leoank/rebelfleet`, labs own their resources and there are
three, per-lab deploy groups, layout by capability, builders import every module,
rebelfleet's own notebook, removals, `old_modules/` only after the server capabilities
are ported from the lab's repo, self-hosted runners).

Wrote `docs/cleanup-plan.md`: the review (F1 to F12), the target design, nine phases
each with its check, six experiments still to run, risks, and five appendices (file
map, contract surface, port list, documents, ADRs to write).

Decided without asking: the plan's proposed points (one namespace `neusis.<capability>`,
closures instead of specialArgs, flakeModules taking the neusis flake as an argument,
lab wiring as option defaults) are marked proposed for Ank; no `PHS` pages and no ADRs
were created, so that the plan is approved before it is recorded as the plan; the lab's
people are not copied into either repo. A first `yajna new agent` call made a duplicate
page, removed before any commit.

The work is under [[REV-20261222-rg6ej3]]. Ank asked for it to be committed after this
session's report (fc8a3bd the notebook pages, 46500cd the plan, 6a5ec32 the review); the
pre-review that followed raised eleven threads, answered in the plan's second draft
([[AGS-20261222-s1w98n]]).
