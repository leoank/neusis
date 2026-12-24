# `neusis machine diff`: the systems, homes and packages of two trees of a flake, compared by
# derivation. The proof that a refactor changes nothing (docs/cleanup-plan.md §4.11).
#
# Flake-parts module that exposes `flake.packages.<system>.fleet-diff`. What is compared
# and how is in the docstring of fleet-diff.py. It runs the `nix` and `git` on PATH: the
# derivations must go into the store of the machine it runs on.
#
# Usage:
#   neusis machine diff <base commit> WORKTREE     (or nix run .#fleet-diff -- …)
{ ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      packages.fleet-diff = pkgs.writers.writePython3Bin "fleet-diff" { } (
        builtins.readFile ./fleet-diff.py
      );
    };
}
