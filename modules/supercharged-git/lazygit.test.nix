# Tests for flake.homeModules.supercharged-git
# (neusis.supercharged-git.tools.lazygit), through the umbrella.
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
              neusis.supercharged-git.tools.lazygit = {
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
      test-enables-lazygit-paging-through-delta = {
        expr = {
          on = home.programs.lazygit.enable;
          pager = home.programs.lazygit.settings.git.paging.pager;
          colorArg = home.programs.lazygit.settings.git.paging.colorArg;
          off = off.programs.lazygit.enable;
        };
        expected = {
          on = true;
          pager = "delta --paging=never";
          colorArg = "always";
          off = false;
        };
      };
    };
}
