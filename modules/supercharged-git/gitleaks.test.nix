# Tests for flake.homeModules.supercharged-git
# (neusis.supercharged-git.tools.gitleaks), through the umbrella.
{ self, ... }:
{
  tests =
    {
      t,
      lib,
      pkgs,
      ...
    }:
    let
      f = t.fixtures;

      withTool =
        extra:
        t.eval.home {
          modules = [
            self.homeModules.supercharged-git
            f.gitIdentity
            {
              neusis.supercharged-git.tools.gitleaks = {
                enable = true;
              }
              // extra;
            }
          ];
        };

      home = withTool { };
      off = t.eval.home {
        modules = [
          self.homeModules.supercharged-git
          f.gitIdentity
        ];
      };
    in
    {
      test-installs-gitleaks = {
        expr = {
          on = t.hasPkg "gitleaks" home.home.packages;
          off = t.hasPkg "gitleaks" off.home.packages;
        };
        expected = {
          on = true;
          off = false;
        };
      };
    };
}
