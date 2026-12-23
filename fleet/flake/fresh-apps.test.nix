# Tests for fleet/flake/fresh-apps.nix: the input is a flake with packages.
{ inputs, ... }:
{
  tests = {
    test-fresh-apps-input-is-a-flake = {
      expr = inputs.fresh-apps ? packages;
      expected = true;
    };
  };
}
