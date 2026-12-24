---
id: EXP-20261224-435dk3
type: experiment
schema_version: 1
title: Does a server built from the library's capabilities alone, with oppy's site data, come out as the lab's oppy does?
asks: Does a server built from the library's capabilities alone, with oppy's site data, come out as the lab's oppy does?                # what it asks; with found:, its line in lists
found: "Yes: with oppy's site data the example has oppy's values, but for the differences the phase chose and the lab's own applications; the first pass found five that were missed"
project: PRJ-0001
status: concluded         # planned | active | paused | concluded | abandoned
outcome: positive           # null | positive | negative | inconclusive | infra
influenced_by: []
created: 2026-12-24
author: agent:claude-neusis-cleanup-server
protocols: []
materials: []
tags: []
review: approved
approval: {by: ank, on: 2026-12-24, in: REV-20261224-3seyax}
---

## Question
Phase 7 of the cleanup ports what a lab server needs from the lab's repository
(`carpenter-shen-lab/neusis`), and `examples/lab-server` puts it together. Does that example, with
oppy's site data in place of its made-up data, come out as the lab's own `oppy`, value by value, or
with a difference that we chose?

## Hypothesis and predictions
H1: the values that make the server what it is agree: kernel modules and parameters, the ZFS pool,
its datasets and their properties, the shared group, the NFS exports, the GPU driver's branch, ssh,
the firewall.
Expected to differ, each by a decision in the phase's notes: no forced import and no import at
activation; scratch 1770 rather than 0770; NFS 4 alone (one port, not three) and the ports each
capability opens rather than one list; no Prometheus, Grafana, Loki or nginx on the server; the
`podman` and `libvirtd` groups; no limits for one user; Overleaf, marimohub and the lab's other
applications, which are its own and not on the port list.
If H1 is false there is a difference nobody chose: a value that was missed or misread in the port.

## Plan
1. The script evaluates `nixosConfigurations.oppy` from a clone of the lab's repository and takes
   from it a fixed list of values, and oppy's site data.
2. It writes the site data as `site.nix` into a copy of the example in a temporary directory, and
   evaluates the same list there. Nothing is built.
3. It prints a table: for each value, equal or not, and both sides where they differ. Addresses,
   serial numbers and hardware ids are replaced by a word before anything is printed.
4. Every difference is named here as chosen, or fixed in the library and the run repeated.

## Success criteria
Every value on the list is equal or has its reason in the conclusion, and Ank finds the reasons good.

## Runs
Listed from each run's `asks:` and `found:` (ADR-0056); metric runs also land in
results.tsv. Notes on the runs as a whole go here.

## Conclusion
Draft by agent:claude-neusis-cleanup-server, 2026-12-24, resting on [[RUN-20261224-4361rb]].

H1 holds, of the configuration as it is evaluated. 24 of 46 groups of values are equal: the pool, its options and datasets, the snapshots
kept, the shared group's id, the NFS exports, the bond, the GPU driver, podman, libvirt, ssh, the
kernel's parameters, ollama, and that ssh alone answers on every network. The others, each with its
reason:

| Differs | Why |
|---|---|
| ZFS import: by force, and of everything at each activation | chosen: pools by name, without force |
| an administrator's groups `podman`, `docker` | chosen: no group that is root by another name; the socket is `wheel`'s on both |
| Prometheus, Grafana, Loki, nginx on the server | chosen: a hub has them |
| the limits for one user | chosen: not ported |
| firewall rules and interfaces | each capability opens its own port, on the cable or the tailnet; NFS 4 needs one port instead of three; 443, 8888 and the rest are the lab's applications |
| the IPMI exporter, and its flag `--native-ipmi` | the lab scrapes it but does not run it; the flag is in the lab's module too, for a host that does |
| where ollama keeps its models | the example uses the shared disks, as the lab's karkinos does |
| an option for the NFS client's module | names are matched on both sides, not only on the server's |
| pool and dataset properties | `dedup=off` and `lz4` are what they are anyway; the snapshot property per period says again what the timers do |
| sudo without a password | the example has no secrets to give a first password with; a lab with `secrets` does |
| `binfmt` for aarch64 | the machine's own line, not a capability's |
| kernel modules `ctr` and `tls`, NetworkManager, `mandb` | the lab's NetworkManager, web server and fish; the example has fixed addresses alone |
| services | Overleaf, marimohub, the people's homes, and tailscale's parts under other names |

This compares what is configured, not what runs: that a service with these values starts is for the
VM tests (`vm-server`, `vm-server-metrics`), and the pre-review found two that did not, ollama and the
IPMI exporter, behind rows that said "equal" or compared a name. Both are fixed; ollama's start is
tested, the exporter's needs a board.

Not compared, and not in the example: the modes under `/work`, where scratch is 1770 instead of 0770
so that members cannot move each other's directories (server.vm.nix has the case), and anything that
only the real GPUs, InfiniBand and IPMI would show.

What it means for the project: a server like oppy can be configured from the library alone (D10), as far as evaluation
and VMs can show, and `old_modules/` holds nothing more for that. The GPU driver, InfiniBand, IPMI and a
disk laid out by disko wait for a real machine.
