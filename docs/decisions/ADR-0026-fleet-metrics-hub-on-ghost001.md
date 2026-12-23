# ADR-0026: Fleet metrics — anvesana monitor on the nodes, a metrics hub on ghost001

Status: accepted (ank, 2026-12-23)
Date: 2026-11-27

## Context
anvesana's phase 9 turns its telemetry logger into a daemon, `anvesana monitor`, which serves
`/metrics` in the Prometheus format (anvesana ADR-0022). Where the metrics are kept is
anvesana ADR-0028: on ghost001, with a keep-list forwarded to Grafana Cloud. The author chose
both on 2026-11-27. The fleet runs no metrics stack. The old v1 module
(`old_modules/modules/nixos/monitoring.nix`) pushed node-exporter data to Grafana Cloud
through Alloy.

## Decision
- **Nodes:** each imports anvesana's `anvesana-monitor` module (NixOS or nix-darwin) and
  `features.agnostic.anvesana-monitor`. The daemon serves :9478; NixOS opens it on
  `tailscale0` only. During a benchmark run, `bench run`'s monitor serves the run's phase on
  :9479 (opened the same way) for anvesana's run-overlay dashboard. Today: curiosity and
  rogue.
- **ghost001:** `features.nixos.metrics-hub`.
  - vmagent scrapes the nodes by tailnet name, adding a `machine` label: job `anvesana` on
    :9478, and job `anvesana-bench` on :9479 every 5 s, down between runs.
  - VictoriaMetrics keeps a year of samples on 127.0.0.1:8428.
  - Grafana serves :3000 on the tailnet only, with anvesana's dashboards from the flake
    input.
  - Its admin password is the agenix secret `grafanaAdminPassword`.
- **Grafana Cloud:** `features.nixos.metrics-hub-grafana-cloud` forwards a keep-list there,
  with the token as the agenix secret `grafanaCloudPrometheusToken`. ghost001 imports it once
  that secret exists.

## Consequences
- The branch needs anvesana's phase 9 merged and the `anvesana` input updated before its
  checks pass on the lock; until then they pass with `--override-input anvesana`.
- Grafana Cloud itself is a terranix stack, `grafana-cloud-leoank`
  (`terranixModules/grafana-cloud`, 2026-12-03): the existing stack adopted by an import
  block, never destroyed from there; the metrics:write access policy and the token the
  forward uses (an output, copied into `grafanaCloudPrometheusToken` with `agenix edit -i`);
  anvesana's dashboards in the stack's Grafana, their datasource uid rewritten to the stack's
  Prometheus. The cloud dashboards show only the keep-list's series.
- `grafanaAdminPassword` and `grafanaSecretKey` are random, made by agenix-rekey's generator;
  ghost001 evaluates once they and the token's placeholder are rekeyed (`agenix generate`,
  `agenix rekey -a`).
- ghost001 must resolve the nodes' short tailnet names (MagicDNS); a node that is off shows
  as down.
