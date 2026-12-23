# Tests for flake.homeModules.supercharged-git
# (neusis.supercharged-git.tools.gh-dash), through the umbrella.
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
              neusis.supercharged-git.tools.gh-dash = {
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
      test-installs-gh-dash = {
        expr = {
          on = t.hasPkg "gh-dash" home.home.packages;
          off = t.hasPkg "gh-dash" off.home.packages;
        };
        expected = {
          on = true;
          off = false;
        };
      };
    };
}
