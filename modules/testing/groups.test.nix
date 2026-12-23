# The harness on itself: a file is its cases, its group is its path, and `t.inert` tells a module
# that acts on import from one that waits for its `enable`.
{ self, ... }:
{
  tests =
    {
      t,
      lib,
      pkgs,
      system,
      ...
    }:
    {
      test-the-group-is-the-files-path = {
        expr = lib.filter (lib.hasInfix "testing/groups") (lib.attrNames self.tests.${system});
        # `./`: nix-unit would take a name that starts with `test` for a case
        expected = [ "./testing/groups" ];
      };

      test-inert-case-holds-for-a-gated-module = t.inert {
        class = "nixos";
        modules = [
          (
            { config, lib, ... }:
            {
              options.probe.enable = lib.mkEnableOption "probe";
              config.environment.etc = lib.mkIf config.probe.enable { probe.text = ""; };
            }
          )
        ];
      };

      test-inert-case-fails-for-one-that-acts = {
        expr =
          let
            case = t.inert {
              class = "home";
              modules = [ { home.file.probe.text = ""; } ];
            };
          in
          case.expr == case.expected;
        expected = false;
      };

      test-a-consumer-without-the-harness-has-no-cases = {
        expr = t.eval.fleet { } ? tests;
        expected = false;
      };

      test-one-package-set-with-overlays = {
        expr = pkgs ? unstable && pkgs ? inputs && pkgs ? git-worktree-custom;
        expected = true;
      };
    };
}
