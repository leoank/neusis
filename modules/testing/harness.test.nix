# Smoke tests for the harness itself: each evaluator comes up on its
# fixture base with no failing assertions.
{ ... }:
{
  tests =
    { t, pkgs, ... }:
    let
      hm = t.eval.home {
        modules = [ ];
      };
      darwin = t.eval.darwin { modules = [ ]; };
      nixos = t.eval.nixos { modules = [ ]; };
    in
    {
      test-hm-base-evaluates = {
        expr = {
          user = hm.home.username;
          stateVersion = hm.home.stateVersion;
          failed = t.failedAssertions hm;
        };
        expected = {
          user = "alice";
          stateVersion = "25.11";
          failed = [ ];
        };
      };

      test-hm-home-dir-matches-platform = {
        expr = hm.home.homeDirectory;
        expected = if pkgs.stdenv.hostPlatform.isDarwin then "/Users/alice" else "/home/alice";
      };

      test-darwin-base-evaluates = {
        expr = {
          primaryUser = darwin.system.primaryUser;
          stateVersion = darwin.system.stateVersion;
          failed = t.failedAssertions darwin;
        };
        expected = {
          primaryUser = "alice";
          stateVersion = 5;
          failed = [ ];
        };
      };

      test-nixos-base-evaluates = {
        expr = {
          stateVersion = nixos.system.stateVersion;
          system = nixos.nixpkgs.hostPlatform.system;
          failed = t.failedAssertions nixos;
        };
        expected = {
          stateVersion = "25.11";
          system = "x86_64-linux";
          failed = [ ];
        };
      };

      test-test-pkgs-have-overlays = {
        expr = pkgs ? unstable && pkgs ? inputs && pkgs ? git-worktree-custom;
        expected = true;
      };

      test-pkg-helpers = {
        expr = {
          names = t.pkgNames [
            pkgs.hello
            pkgs.jq
            pkgs.hello
          ];
          has = t.hasPkg "jq" [ pkgs.jq ];
          hasNot = t.hasPkg "jq" [ pkgs.hello ];
        };
        expected = {
          names = [
            "hello"
            "jq"
          ];
          has = true;
          hasNot = false;
        };
      };
    };
}
