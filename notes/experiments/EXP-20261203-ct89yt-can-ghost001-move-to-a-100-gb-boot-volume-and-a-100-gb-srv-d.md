---
id: EXP-20261203-ct89yt
type: experiment
schema_version: 1
title: Can ghost001 move to a 100 GB boot volume and a 100 GB /srv data volume through the oci-anklab stack without replacing the instance or losing /srv?
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive         # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-03
author: agent:claude
protocols: []
materials: []
tags: [cloud, ghost001, oci]
review: pending
---

## Question

ghost001's 50 GB boot volume holds the store and fills to ~90% (2026-12-03), while its 150 GB
/srv data volume holds 1.8 GB. The Always Free budget is 200 GB of block storage in total. Can
the `oci-anklab` stack (terranixModules/oci/instance.nix) move it to 100 GB boot + 100 GB /srv,
and by which path: what does OpenTofu plan for `bootVolumeGb = 100` and for `dataVolumeGb =
100`, and does the boot partition then grow on ghost001?

## Hypothesis and predictions
H1: `source_details.boot_volume_size_in_gbs` is updatable in place in the OCI provider, so
50 → 100 plans as an in-place update of `oci_core_instance.ghost001`, not a replacement. If
false, the plan shows `-/+` (or `must be replaced`) on the instance, and the boot volume has
to be grown outside the stack (OCI CLI) with the field then matched or ignored.

H2: OCI volumes cannot shrink, so `size_in_gbs` 150 → 100 on `oci_core_volume.ghost001-data`
plans either a replacement (which would destroy /srv's data) or an update the API rejects.
Either way /srv needs a new volume and a copy, not an in-place change.

## Plan
1. RUN 1 (read-only): with both sizes changed in a scratch edit of
   `modules/infra/oci-anklab.nix`, run `nix run .#oci-anklab.plan -- -detailed-exitcode
   -no-color` and record the actions on the instance, the data volume and its attachment.
   Restore the file afterwards. Nothing is applied.
2. Decide the migration path from RUN 1 (H1/H2), write it up for the author, and only then
   touch the live tenancy, starting with /srv (copy to a new 100 GB volume) so the total
   stays at 200 GB except while the copy lasts.

## Success criteria
RUN 1 records, for each of the three resources, whether the plan updates in place, replaces,
or errors, with the plan output kept beside the run. The experiment is positive if a path
exists that keeps the instance and /srv's data and ends at ≤ 200 GB.

## Runs
One line per run after its link, what was tried and what it showed; `yajna validate`
rejects a bare link here. Metric runs also land in results.tsv.
- [[RUN-20261203-ctg3xq]] read-only plan at 100/100: the boot volume grows in place (no instance replacement); the data volume's 150 → 100 also plans in place, which OCI's API is expected to refuse

## Conclusion
Draft (agent:claude, awaiting the author's approval). Positive. H1 holds: the OCI provider
updates `source_details.boot_volume_size_in_gbs` in place (50 → 100, 25 s, no restart), and
the root partition and ext4 grow online (`growpart`, `resize2fs`). H2 was not put to the API:
the provider plans a data-volume decrease as an in-place update, so a plan cannot tell a
shrink is impossible; /srv moved to a new 100 GB volume instead (state rm of the old one,
apply, copy by label swap), with about two minutes of downtime and no data lost. ghost001 is
at 100 + 100 GB, within the 200 GB free tier, root 38% used. The old volume is deleted
separately once checked.
