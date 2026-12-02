---
id: EXP-20261202-rabxdn
type: experiment
schema_version: 1
title: "Is a signed file cache on Ceph safe as the lab default: pushing only what upstream lacks, two writers at once, pruning, SLURM jobs on both ends, and a missing mount?"
project: PRJ-0001
status: concluded         #
review: pending
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: [EXP-20261202-paxk6w]
created: 2026-12-02
author: agent:claude-neusis-lgspark-nix
protocols: []
materials: []
tags: []
---

## Question
Ank chose (2026-12-02) the signed file cache on Ceph as the default way builds move between the
lab machines ([[EXP-20261202-paxk6w]]). That experiment left four things open, and showed a
fifth: `nix copy` pushed the whole runtime closure (glibc, libgcc, libidn2, libunistring next to
the one lab path), so a CUDA closure would put gigabytes of what cache.nixos.org and
cache.nixos-cuda.org already serve on Ceph. Before the recipe goes into the guide: can a push be
limited to what the upstream caches lack, do two writers at once leave the cache consistent, how
is it pruned safely, do SLURM jobs push and fetch through it, and what does a machine without the
mount do?

## Hypothesis and predictions
H1 (push only what upstream lacks): pushing with `nix copy --no-recursive` just the closure paths
that `nix path-info --store https://cache.nixos.org` does not know puts only the lab path on Ceph;
a consumer fetches it from Ceph and the rest of the closure from cache.nixos.org. If false,
`nix copy --no-recursive` refuses a path whose references are not in the file cache, or the
consumer cannot assemble the closure from two caches.
H2 (two writers): lgspark4 and lgspark5 push the same five store paths at the same second, each
with its own, different contents (a non-deterministic build, as zstd turned out to be). The
cache stays consistent: `nix store verify --all` on it passes, and lgspark1 fetches all five.
Each narinfo names one of the two NARs; the other is an orphan. If false, a narinfo points to a
missing or mismatched NAR (a torn write).
H3 (pruning): the file cache has no GC. Deleting a narinfo (pruning by age) whose dependent stays
in the cache does not break consumers: fetching the dependent builds the pruned dependency
locally (or fetches it upstream) and substitutes the rest. A sweep that deletes NARs no narinfo
names leaves `verify --all` passing. If false, a pruned dependency makes the dependent unfetchable.
H4 (SLURM): a job on one x86_64 node builds a lab path in the sandbox and pushes it, signed with
the key in the shared home; a job on another node then fetches it (nothing to build). x86_64 and
aarch64 paths coexist in one cache.
H5 (missing mount): with `file://<dir>` among the substituters and `<dir>` absent (Ceph not
mounted, or a typo under a writable parent), nix warns and carries on with the other
substituters, and does not create the directory. If false, every nix command on such a machine
fails, or a stray cache appears.

## Plan
`notes/runs/RUN-20261202-rae3w2/run.sh` from rogue, against a scratch cache
`/cephfs/kumar/nix-cache-exp` (emptied at the start; the real cache is set up only after this).
The lab flake (`lab/`) is salted per run, so every path is new: `hello-lab` (nixpkgs' hello,
renamed; its closure is glibc and friends from cache.nixos.org), `big1..5` (64 MB from
`/dev/urandom`, so two builds never agree), and `top`, which references `dep`. The signing key
`lmb-cache-1` moves to `~/.config/nix/` (0600, the shared home) so jobs can sign; the old
`spark-cache-1` on lgspark4's `/ssd` is retired. Order: H1 lgspark4 → lgspark5; H2 both sparks
build `big1..5`, then push at an agreed second, lgspark1 verifies and fetches; H3 lgspark4
pushes `top`, its `dep` narinfo is deleted, lgspark5 fetches `top`, then the orphan sweep and
verify; H4 two `srun` jobs from hex, the second excluded from the first's node; H5 on lgspark1.

## Success criteria
H1–H3 and H5 hold: the guide gets a push command that filters upstream paths, a prune recipe,
and the cache goes into every machine's substituters without harm where Ceph is absent. H4 holds:
SLURM jobs use the same cache. Any false prediction changes the recipe before it is written down.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261202-rae3w2]] the five follow-ups against a scratch cache, three attempts (two script bugs): H2, H4 hold; H1 false (a file cache needs the whole closure); H3 false as stated (a pruned reference makes its dependents rebuild); H5 half (a writable parent gets an empty cache)

## Conclusion
Draft (agent, 2026-12-02), for Ank to approve. The Ceph file cache holds up as the lab default,
with three changes to the recipe that this run forced.

H1 is false: a file binary cache refuses a path unless it already holds every reference
(`cannot add … because the reference …glibc… is not valid`), and no store setting turns that off.
So the push is the plain `nix copy` of the whole closure, upstream paths included. Each path is
stored once however many closures share it, so the cost is one mirror of the upstream paths the
lab actually uses (11 MB for hello; for a CUDA/PyTorch closure, several GB per nixpkgs bump).
Skipping upstream paths needs a server that does not check references, as attic does.

H2 holds: two sparks pushing the same five paths in the same few milliseconds, with different
contents, left a consistent cache (each narinfo names one NAR that matches it; the loser's NAR
is an orphan), verified and fetched from a third spark.

H3, as stated, is false: deleting the narinfo of a path that another cached path refers to does
not just cost that path. A consumer then rebuilds the dependent too, although its narinfo is
still there, and the dry run wrongly promises a fetch. `nix store verify --all` does not notice.
So pruning must remove whole closures: delete a narinfo only together with every narinfo whose
References name it (repeat until nothing changes), then sweep NARs that no narinfo names. The
orphan sweep itself was safe here; a sweep running while someone pushes could delete a NAR whose
narinfo is not written yet, so it should skip NARs younger than a day (not tested).

H4 holds: SLURM jobs push (signed with the key in the shared home) and fetch on other nodes, and
x86_64 and aarch64 paths share one cache.

H5 holds where Ceph is not mounted (one warning per command, nothing created), but a
`file://` path under a writable parent that holds no cache gets an empty one created. So the
substituter line must name the real cache dir exactly, and a wipe of the cache is undone silently
by the next nix command.

Not tested: pushes from many jobs at once at scale, and cache size over time.
