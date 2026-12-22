# ADR-0037: The fleet stays on stable releases, and the bot moves the inputs pinned to a release or a tag

Status: proposed (the choice is Ank's, 2026-12-22; this text awaits their review)
Date: 2026-12-22

## Context
`update-inputs.yml` runs `nix flake update` daily, which moves an input along the ref its URL
names. nixpkgs, nix-darwin, home-manager, stylix and nixvim name a release branch (26.05) and
comin names a tag (v0.14.0), so nothing moved them on. 26.11 was out, and upstream had marked
26.05 deprecated, before anyone noticed.

Two ways to keep them moving: follow unstable, which has no ref to move, or have the bot change
the ref. Tried on the fleet (EXP-20261222-er1bxe): 26.11 needed three config fixes to
evaluate, unstable the same three and one more, with about as much to build on each. Building
26.11 then found two more.

## Decision
- Stay on stable. Breaking changes then come mostly twice a year, not on any day. The daily bump
  is one commit for all inputs, so on unstable one break would also hold back security fixes.
  `pkgs.unstable` stays for single packages.
- `move-pins.yml` checks daily for a new release and, separately, for new tags.
  - A release counts once nixpkgs has its plain tag and every release-pinned input has the
    matching branch, so they move together. The inputs are found by their URLs, not listed.
  - The move goes to its own branch, `auto/pins-releases` or `auto/pins-tags`, and lands on
    main when the gates pass. The daily bump carries on meanwhile.
  - When it fails, it alerts like the bump. Fixes are pushed to that branch, and the next run
    merges main into it and keeps them.
- zotero on macOS comes from its Homebrew cask: nixpkgs marks its Firefox ESR insecure.

## Consequences
- A release still needs a person for config fixes. The bot makes it visible and retries it.
- The running comin deploys the new release, so on a Mac it must already support it. comin 0.14
  ran nix-darwin's `activate-user`, which 26.11 removed, so rogue's deploy failed and stayed on
  26.05 (2026-12-22); comin 0.15 needed one manual switch.
- comin updates itself through this. The gates run it on NixOS in a VM but only build it for
  macOS, so a comin that breaks on rogue is found there; ghost001 gets it a day later.
- CI doesn't build curiosity (ADR-0029), so a release that only fails to build there still lands,
  as 26.11 would have (its kernel). curiosity then stays on its last good system.
  CI is to build it once the attic cache works ([cache.md](../cache.md)).
- `stateVersion` is not touched. New consumer repos from the CLI get the new release's refs, but
  their default `stateVersion` is moved by hand.
