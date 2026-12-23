# Tests for flake.homeModules.supercharged-git
# (neusis.supercharged-git.tools.act), through the umbrella.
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
              neusis.supercharged-git.tools.act = {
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
      test-installs-act = {
        expr = {
          on = t.hasPkg "act" home.home.packages;
          off = t.hasPkg "act" off.home.packages;
          failed = t.failedAssertions home;
        };
        expected = {
          on = true;
          off = false;
          failed = [ ];
        };
      };
    };
}
