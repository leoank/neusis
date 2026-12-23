---
id: PHS-20261223-0gv01t
type: phase
schema_version: 1
title: "Cleanup 6: the CLI"
project: PRJ-0001
status: done
since: 51f7157aeada87740bb2f0bbd7b018997b074612
until: 72017e7c9b016bc89ff6afc7ad75a4f0deb0fb59
commits: [f4d3d437c83ec55ffc7fa302e47ff0e475c96495, f137175fda9534f14aec255db6927ff3b9d6bafe, f3f3a6b5491dda4494fa11493f82ca243f2236e7, a4e6af131da877e2752ef72b81d7d8212f533177, 5f076e4ff21c49a315a340871cb5dd9ea3399708, 9e6402402d44e6b8a74b3da4e16bcc22a294cd29, 458ab8d196006c70dbcdca19728d6d6e12541ce7, 23548c80c2fd0528c26871c30f45d4cbf6bf3192, 97b5078ad19539048e4d1d4ab6c1f525edb215aa, e98d408648596db7ad6be0f48004d97074616d85, f365d822a7c43dfa11eb37e606276fc734089566, 549f12a00f03bc7bde749875e7a2a97d744cd525, afb1698e76c278d1d4c3074a06a3bd1d0445858d, f42dd066dfe14eba66688c07a6ef45410ed04f14, f9be4b779b0bdca4c4d14bf84c3220f8287aa69e, 06c5cef94d680384e07ad91b1bbd45ba28f49242, 30c5917228ea0e6806657f95af8d88f7cb98d6e9, e46ae85264a81801e05067397374920e05db5f2f, 2932ba5611e4f41a37c6bf6171d89833f9868749, e73351534143fa46a3330f879864d9ef6fe045f9, 72017e7c9b016bc89ff6afc7ad75a4f0deb0fb59]
created: 2026-12-23
author: agent:claude-neusis-cleanup
tags: []
---

## Goal
The CLI of `docs/cleanup-plan.md` §4.10. Plan §5, phase 6; ADR-0049, 0051. This phase renames programs, so machines change by a list written first.
Check: `fleet-diff --expect`, T0, T1, the scaffold test; on rogue, after Ank switches, `neusis` lists the extensions of what rogue runs.

## Progress
One item per piece of work, ticked when it lands; add items as the plan grows and keep the
done ones. The project page's *Progress* lists this phase on one line.
- [x] The dispatcher and the three Go programs
- [x] The shell programs as extensions; `update promote` with a gate per group and keys qualified by lab
- [x] `neusis access`
- [x] `neusis test`, with `--changed` and `--checks`; the heavy groups made lighter
- [x] doctor evaluates
- [x] Scaffolds on the new schema, evaluated in CI
- [x] The fleet's names out of the CLI; the release builds the core
- [x] Left from phase 1: the `flake` kind of `neusis add feature` and its template, `schema.json` and `extract.nix` on the schema as it is, the comment in `internal/cloud/cloud.go` that names `docs/cloud-terranix-spec.md` (now `docs/history/`)

## Notes
Left by phases 1 to 5, which may not change an installed program:
- `cli/`: the scaffolds and `neusis add` write the old schema (registries, `mkNeusisFlake`), and
  the `flake` kind of `neusis add feature` a file the schema refuses; the snapshot of the option
  descriptions; `internal/schema/extract.nix` reads `modules/lib/neusis-options.nix`, now
  `modules/core/schema.nix`; `internal/cloud/cloud.go` names the moved spec and takes bootstrap
  keys from `modules/secrets/bootstrap`; `cli/README.md` names the old schema file.
- The links `modules/secrets/{anklab,bootstrap}`. `neusis-ts-authkey rotate` works through them,
  but ends by naming a path `git add` refuses. Gone once `neusis cloud bootstrap` and
  `neusis.tailscale.admin.secretsDir` name `fleet/secrets/`.
- The M6 test's list of four files (`core/rules.test.nix`): `neusis-promote.sh` (its signers
  fallback to `registry.signers.anklab` and its help), `custom.kbd`, `launcher.sh`, and
  `hammerspoon.nix`. For the last, put the config in a directory of its own, with
  `hammerspoon.test.nix` beside the module.
- Old paths in comments inside installed scripts: `_follow/follow.sh`, `proot-home/_files/`.

Expected to differ from `main`, written before the first change (the `--expect` list is made
from it, and anything else that differs is a fault):
- The programs themselves: `neusis` (the core alone), new `neusis-builders` and
  `neusis-machine`; `neusis-ts-{authkey,routes,devices}` and `neusis-ts-<profile>` become
  `neusis-ts`; `neusis-switch-check`, `comin-watch`, `neusis-promote` and `neusis-follow`
  become `neusis-update`; `neusis-notify` keeps its name; `smb-<mount>` becomes `neusis-smb`;
  `fleet-diff` becomes `neusis machine diff`; new `neusis-access`; `neusis-test`.
- What holds or names them: the package sets of systems and homes; the auto-update hook and
  comin's configuration, the pre-switch check, the disk alert, curiosity's backup alert, the
  SMB mount jobs, the followers' timers and the proot launchers, and what contains those
  (units, launchd plists, `etc`, activation scripts, the generation).
- No option value besides package lists and those paths, and no secret.

Not renamed: the marker comments `// neusis-ts-routes <router> begin|end`. They are in the
tailnets' live policies, and a program that looks for others finds no block.

Step 1, the dispatcher and the Go programs: T0 500/500 on both systems, `vm-packages` and
`vm-build-cluster` pass. `fleet-diff main` differs in the three programs, `system-path`,
`home-manager-path` and `system-applications` (macOS's application folder, made from the same
package list; missing from the list above by name).
- An extension's name is one word. The listing runs `--help` on every `neusis-<word>` on PATH,
  and `neusis-ts-<profile>`, on machines not switched yet, acts on any call.
- `neusis machine decrypt` is kept from `neusis anywhere decrypt`; the plan's table leaves it out.

Step 2, tailscale: T0 500/500 on both systems, `vm-tailscale` passes. Against step 1 the
machines and homes differ in the package sets, `etc`, the home's files, and the lists made from
those (`hm-putter.json`, `activate-system-start` and `darwin-system-*`, which name each /etc
link, and `home-manager-applications` and `-fonts`): not in the list above by name.
- Otherwise than the plan (§4.10, "the two sets need no wrapper to combine"): a group whose
  commands come from the system and from the home would be two executables of one name, and
  only the first on PATH runs. `neusis-ts` is one package without configuration, installed by
  both, which runs what each side links under `/etc/neusis/ts` and `~/.config/neusis/ts`.
  `neusis update` is the same case (`watch` in a home) and has no configuration of its own.

Step 2, the rest: T0 500/500 on both systems, `vm-auto-update` and every `run-*` case pass, and
each commit's `fleet-diff` against the one before finds nothing outside the list.
- `neusis update` is installed by what updates itself. The option `neusis.auto-update.watch` for
  homes is gone: a machine that comin updates has the command, elsewhere nothing was to watch.
- `run-neusis-extensions` installs the extensions together and fails when one does not answer
  the listing. `neusis smb` is made from a machine's shares and is not in it.
- Otherwise than the plan's "a gate per group from its `ci`": a leading group also waits for the
  builds of the groups that trail it. By the plan's words `canary` would move without
  ghost001's build, and `stable` follows what `canary` ran.
- Dry run on a clone of origin with main at 51f7157: `anklab/canary` would move once rogue is
  built, held without it, `anklab/stable` waits; both members evaluate as enrolled.
- Not run: the workflows themselves. That a called workflow's outputs reach the caller when one
  of its jobs failed is GitHub's word, not tried; without them `tests` is not `true`, and every
  group holds.

For Ank before the merge:
- `stable` waits one more soak (a day) after the first promotion, once.
- The issue "auto-update: canary held" (102 now; Ank closed 100) is under the old name: after the
  merge no run closes it, so close it by hand.
- `DEPLOY_HOLD` takes `<lab>/<group>` (it is not set today).

Step 3, `neusis access`: `run-neusis-access` compares it with the fixtures' labs, T0 500/500, no
machine or home differs. It is in the dev shell, not on machines: it reads the fleet. Beyond the
plan, it marks the machines of which only homes are managed, where the model decides nothing.

Step 4, `neusis test`: `run-neusis-test-select` has the selection rule's cases, T0 500/500 on both
systems, every machine and home equal.
- Beyond D22: a file of `fleet/`, or of a `labs/` or `users/` directory, selects every group of a
  lab or a user, since those evaluate whole machines; a file no rule knows selects everything.
- Seconds per group, four at once on rogue, before and after evaluating each whole system once:
  `cloud/lib` 19.9 → 1.8 (its look at the qcow2's path was `oci-base-image`'s case, less strict),
  `cloud/oci-base-image` 19.3 → 15.4 (untouched), `core/default-sets` 12.7 → 10.9,
  `auto-update/auto-update` 12.4 → 9.4. Left alone: `curiosity` 23.4 (the live disk, evaluated
  whole on purpose) and `core/access` 8.3 (a fleet per case). The suite: 67 → 61 s.

Step 5, doctor: `flake.neusis.doctor` is `[{ severity; where; message; }]`; errors stop the
configurations, as `lib.labs.problems` did, whose place it takes (`problemsIn <lab>` is a lab's).
New errors: a home on a machine no lab has, an ssh key file that is not there, a Mac without the
`darwin` input. The harness's own second fleet had the first. This fleet has none.

Step 6, the scaffolds: `.github/scripts/scaffold.sh` writes a fleet of each style with every
`add` and evaluates it on all three systems, runs its tests, compares `flake.nix` with what
`write-flake` makes (which found the template a line off) and asks `doctor --strict`.
- `registry` and `feature` are gone, `lab` and the module type `system` are new. A module comes
  with a test.
- A released binary fetches templates from `main` and fills them with its own data, and keeps them
  a day. So they moved to `cli/internal/tmpl/v2`, here and in the cache (`tmpl-v2`, `schema-v2`):
  one of before gets a 404 and keeps the templates it was built with, and a new one does not read
  what an old one cached.
- The wizard's texts are `lib.cli.schema`; a test holds the JSON to it.

Step 7: `machine bootstrap` takes `--host-keys` and needs `--stack` or `--ip`. The links under
`modules/secrets/` and the M6 test's list of exceptions are gone; `neusis ts authkey` ends with a
path `git add` takes. The comments in dinit's service files keep the old path: a home restarts a
service whose file changed, and these run saarthi's shells and sandhi. kanata's config lost two
names, so it restarts once on rogue and curiosity.

At the end, `fleet-diff main 549f12a`: 108 derivations changed in themselves, all in the list.

For Ank before the merge, besides the above:
- `gh-pages` has a commit that needs this on `main`: the CLI reference was built from a Go package
  that is gone. Push it right after `main`, or the site's build fails (the published one stays).
- Release the CLI (a `v*` tag) after the merge: the installed core is otherwise the old one, which
  writes registries. The plan asks for it with the scaffold change (4.12).
- Commands renamed that fingers may know: `comin-watch` is `neusis update watch`, `smb-<mount>` is
  `neusis smb <mount>`, `neusis-ts-<tailnet>` is `neusis ts switch <tailnet>`, `neusis cloud` is
  `neusis machine`.

The pre-review raised fourteen threads in three passes, all settled. One would have blocked:
`neusis ts switch` refused every profile but the last by name, which the VM test, switching to the
last, did not see. Now each is switched to, there and in `run-neusis-ts`.

At the end (72017e7): T0 507/507 on both systems, 403/403 for the library alone; T1 on the three
systems, with the fleet and without; the seven VM tests; both scaffolds and the example;
`fleet-diff main` with nothing outside the list; the docs site builds. Seen in it and left:
`.github/scripts/move-pins.sh:32` pipes into `grep -q` under pipefail as `neusis-ts` did, so it can
miss a release branch that is there. It is older than this phase.

