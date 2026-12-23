# Tests for flake.homeModules.supercharged-git
# (neusis.supercharged-git.tools.pre-commit), through the umbrella.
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
              neusis.supercharged-git.tools.pre-commit = {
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
      test-installs-pre-commit-with-template-dir = {
        expr = {
          pkg = t.hasPkg "pre-commit" home.home.packages;
          templateDir = home.programs.git.settings.init.templateDir;
          off = off.programs.git.settings ? init;
        };
        expected = {
          pkg = true;
          templateDir = "~/.config/git/template";
          off = false;
        };
      };

      test-auto-install-off-leaves-git-init-alone = {
        expr = (withTool { autoInstall = false; }).programs.git.settings ? init;
        expected = false;
      };
    };
}
