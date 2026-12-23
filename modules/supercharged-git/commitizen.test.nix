# Tests for flake.homeModules.supercharged-git
# (neusis.supercharged-git.tools.commitizen), through the umbrella.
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
              neusis.supercharged-git.tools.commitizen = {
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
      test-installs-cz-with-git-alias = {
        expr = {
          pkg = t.hasPkg "commitizen" home.home.packages;
          alias = home.programs.git.settings.alias.cz;
          offAlias = off.programs.git.settings ? alias;
        };
        expected = {
          pkg = true;
          alias = "!cz commit";
          offAlias = false;
        };
      };
    };
}
