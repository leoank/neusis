<!--
  The sidebar. This is mdBook's SUMMARY.md syntax with one addition:
  a line holding only the HTML comment "gen:NAME" is replaced by the
  pages generator NAME produces (see gen/render/__main__.py), indented
  like the marker. Comments are stripped from the generated SUMMARY.md.

  - src/…           hand-written pages, edited in this branch
  - upstream/…      guides imported from neusis's docs/ on main
  - reference/…     generated from the neusis source; never edit
-->

# Summary

[Introduction](index.md)

# Guide

- [Installation](guide/installation.md)
- [Quickstart](guide/quickstart.md)
- [Concepts](guide/concepts.md)
- [Using modules](guide/using-modules.md)
- [Secrets](guide/secrets.md)
- [Using neusis without the CLI](guide/library.md)

# Tutorials

- [supercharged-git](upstream/supercharged-git/tutorial.md)
- [supercharged-shell](upstream/supercharged-shell/tutorial.md)
- [terminal-velocity](upstream/terminal-velocity/tutorial.md)
- [agent-harness](upstream/agent-harness/tutorial.md)
- [hammerspoon](upstream/hammerspoon/tutorial.md)
- [kalam (Neovim)](upstream/kalam/base.md)
  - [Git workflow](upstream/kalam/git-workflow.md)
  - [kalam-full (LaTeX)](upstream/kalam/full.md)
  - [Writing LaTeX](upstream/kalam/latex-tutorial.md)
  - [kalam-zero (no Nix)](upstream/kalam/zero.md)

# Reference

- [Overview](reference/index.md)
- [CLI](reference/cli/index.md)
  <!-- gen:cli -->
- [flake.neusis schema](reference/flake-schema.md)
- [flakeModules](reference/flake-modules.md)
- [Library functions](reference/lib/index.md)
  <!-- gen:lib -->
- [Home Manager modules](reference/home-modules/index.md)
  <!-- gen:home-modules -->
- [System modules](reference/system-modules/index.md)
  <!-- gen:system-modules -->
- [Packages](reference/outputs.md)

# Development

- [Repository layout](upstream/overview.md)
- [Architecture](upstream/architecture.md)
- [Decisions](upstream/decisions/README.md)
  - [ADR-0001: Lab notebook and ADRs](upstream/decisions/ADR-0001-record-work-in-a-yajna-notebook.md)
  - [ADR-0002: Dendritic layout](upstream/decisions/ADR-0002-dendritic-layout.md)
  - [ADR-0003: Typed flake.neusis schema](upstream/decisions/ADR-0003-typed-neusis-schema.md)
  - [ADR-0004: Cross-platform modules](upstream/decisions/ADR-0004-cross-platform-modules.md)
  - [ADR-0005: Opt-in modules and features](upstream/decisions/ADR-0005-opt-in-modules-and-features.md)
  - [ADR-0006: Secrets with agenix-rekey](upstream/decisions/ADR-0006-agenix-rekey-secrets.md)
  - [ADR-0007: Test ladder](upstream/decisions/ADR-0007-test-ladder.md)
  - [ADR-0008: One tailnet with profiles](upstream/decisions/ADR-0008-one-tailnet-with-profiles.md)
  - [ADR-0009: Archiving v1](upstream/decisions/ADR-0009-archive-v1.md)
  - [ADR-0010: OpenTofu and encrypted state](upstream/decisions/ADR-0010-opentofu-terranix-encrypted-state.md)
  - [ADR-0011: Base image and bootstrap](upstream/decisions/ADR-0011-base-image-and-bootstrap.md)
  - [ADR-0012: comin and signed deploy branches](upstream/decisions/ADR-0012-comin-signed-deploy-branches.md)
  - [ADR-0013: GitHub App bot](upstream/decisions/ADR-0013-github-app-bot.md)
  - [ADR-0014: attic binary cache](upstream/decisions/ADR-0014-attic-cache-on-spirit.md)
  - [ADR-0015: Design records on this site](upstream/decisions/ADR-0015-site-publishes-design-records.md)
  - [ADR-0016: kalam-zero](upstream/decisions/ADR-0016-kalam-zero.md)
  - [ADR-0017: Plugins inlined into kalam-zero](upstream/decisions/ADR-0017-kalam-zero-inlines-pure-lua-plugins.md)
  - [ADR-0018: No bundle; mini inlined](upstream/decisions/ADR-0018-kalam-zero-no-bundle-inline-mini.md)
  - [ADR-0019: Mail in a local maildir](upstream/decisions/ADR-0019-mail-maildir-notmuch-aerc.md)
  - [ADR-0020: curiosity as a live disk](upstream/decisions/ADR-0020-curiosity-live-disk-host-key-from-a-data-drive.md)
  - [ADR-0021: Concurrent tailnets through sandhi](upstream/decisions/ADR-0021-concurrent-networks-through-sandhi.md)
  - [ADR-0022: Stable code signing on darwin](upstream/decisions/ADR-0022-stable-darwin-code-signing-from-agenix-keys.md)
  - [ADR-0023: curiosity's sandhi identity](upstream/decisions/ADR-0023-curiosity-keeps-its-sandhi-identity-on-sparkdata.md)
  - [ADR-0024: curiosity installed next to Windows](upstream/decisions/ADR-0024-curiosity-installed-next-to-windows-btrfs-on-luks-with-tpm-unlock.md)
  - [ADR-0025: LMB file cache on Ceph](upstream/decisions/ADR-0025-lmb-machines-share-builds-through-a-signed-file-cache-on-ceph.md)
  - [ADR-0026: Fleet metrics hub](upstream/decisions/ADR-0026-fleet-metrics-hub-on-ghost001.md)
  - [ADR-0027: LMB file cache on /flash](upstream/decisions/ADR-0027-lmb-nix-file-cache-moves-to-flash.md)
  - [ADR-0028: Spark homes in proot](upstream/decisions/ADR-0028-spark-homes-run-home-manager-behind-a-swapped-home-in-proot.md)
  - [ADR-0029: curiosity follows canary](upstream/decisions/ADR-0029-curiosity-follows-canary-out-of-ci.md)
  - [ADR-0030: Spark homes updated by a cron tick](upstream/decisions/ADR-0030-spark-homes-kept-up-and-updated-by-a-cron-tick.md)
  - [ADR-0031: Standalone homes follow deploy branches](upstream/decisions/ADR-0031-standalone-homes-follow-deploy-and-testing-branches-like-comin.md)
  - [ADR-0032: Sparks as aarch64-linux builders](upstream/decisions/ADR-0032-the-sparks-are-the-aarch64-linux-builders-under-their-sandhi-names.md)
  - [ADR-0033: One signing job per scope](upstream/decisions/ADR-0033-one-signing-job-per-scope-with-a-registry-of-programs.md)
  - [ADR-0034: Remote builders in a runtime file](upstream/decisions/ADR-0034-remote-builders-live-in-a-runtime-file-edited-with-neusis-builders.md)
  - [ADR-0035: Attic client module](upstream/decisions/ADR-0035-attic-client-module-pushes-with-watch-store-on-nixos-and-post-build-hook-on-darwin.md)
  - [ADR-0036: Lab builds shared through harmonia](upstream/decisions/ADR-0036-lab-machines-share-builds-through-harmonia-and-attic-on-spirit-takes-pushes-from-outside.md)
  - [ADR-0037: Stable releases, moved by the bot](upstream/decisions/ADR-0037-stay-on-stable-releases-and-let-the-bot-move-the-pinned-refs.md)
  - [ADR-0038: neusis is a library](upstream/decisions/ADR-0038-neusis-is-a-library-the-fleet-lives-in-rebelfleet.md)
  - [ADR-0039: A lab owns its resources](upstream/decisions/ADR-0039-a-lab-owns-its-resources.md)
  - [ADR-0040: Laid out by capability](upstream/decisions/ADR-0040-laid-out-by-capability-with-tests-beside-the-code.md)
  - [ADR-0041: The builders import every module](upstream/decisions/ADR-0041-builders-import-every-module.md)
  - [ADR-0042: Access in Cedar's terms](upstream/decisions/ADR-0042-access-is-a-model-in-cedars-terms.md)
  - [ADR-0043: The lib is three layers](upstream/decisions/ADR-0043-the-lib-is-three-layers.md)
  - [ADR-0044: Platform parts from `_class`](upstream/decisions/ADR-0044-a-module-picks-its-platform-parts-from-class.md)
  - [ADR-0045: A lab's wiring is option defaults](upstream/decisions/ADR-0045-a-labs-wiring-is-option-defaults.md)
  - [ADR-0046: Refactors proven by equal derivations](upstream/decisions/ADR-0046-a-refactor-is-proven-by-equal-derivations.md)
  - [ADR-0047: One option namespace per capability](upstream/decisions/ADR-0047-one-option-namespace-per-capability.md)
  - [ADR-0048: Library code closes over its own flake](upstream/decisions/ADR-0048-library-code-closes-over-its-own-flake.md)
  - [ADR-0049: The CLI and its extensions](upstream/decisions/ADR-0049-the-cli-is-a-core-with-extensions-on-path.md)
  - [ADR-0050: Porting v1's server capabilities](upstream/decisions/ADR-0050-v1-server-capabilities-are-ported-then-old-modules-goes.md)
  - [ADR-0051: The test harness](upstream/decisions/ADR-0051-the-test-harness-a-file-is-its-cases.md)
  - [ADR-0052: Growing a capability in a fleet](upstream/decisions/ADR-0052-a-capability-can-be-grown-in-a-fleet.md)
- [Testing](upstream/testing.md)
- [Porting log (frozen)](upstream/history/porting.md)
- [About this site](contributing/docs-site.md)
