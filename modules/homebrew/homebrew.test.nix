# Tests for darwinModules.homebrew: declarative taps
# for the primary user, immutable.
{ self, inputs, ... }:
{
  tests =
    { t, lib, ... }:
    let
      cfg = t.eval.darwin {
        modules = [
          self.darwinModules.homebrew
          {
            neusis.homebrew.enable = true;
            nix-homebrew.taps."graelo/homebrew-tap" = inputs.pumas-tap;
          }
        ];
      };
    in
    {
      test-taps-for-the-primary-user = {
        expr = {
          on = cfg.nix-homebrew.enable;
          user = cfg.nix-homebrew.user;
          taps = builtins.attrNames cfg.nix-homebrew.taps;
          mutable = cfg.nix-homebrew.mutableTaps;
          autoMigrate = cfg.nix-homebrew.autoMigrate;
          failed = t.failedAssertions cfg;
        };
        expected = {
          on = true;
          user = "alice";
          taps = [
            "graelo/homebrew-tap"
            "homebrew/homebrew-cask"
            "homebrew/homebrew-core"
          ];
          mutable = false;
          autoMigrate = true;
          failed = [ ];
        };
      };
    };
}
