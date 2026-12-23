# Tests for flake.homeModules.supercharged-git
# (neusis.supercharged-git.tools.delta), through the umbrella.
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
              neusis.supercharged-git.tools.delta = {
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
      test-enables-delta-with-git-integration = {
        expr = {
          on = home.programs.delta.enable;
          gitIntegration = home.programs.delta.enableGitIntegration;
          theme = home.programs.delta.options.syntax-theme;
          navigate = home.programs.delta.options.navigate;
          off = off.programs.delta.enable;
          failed = t.failedAssertions home;
        };
        expected = {
          on = true;
          gitIntegration = true;
          theme = "Dracula";
          navigate = true;
          off = false;
          failed = [ ];
        };
      };

      test-options-replace-defaults = {
        expr =
          (withTool {
            options = {
              syntax-theme = "gruvbox";
            };
          }).programs.delta.options;
        expected = {
          syntax-theme = "gruvbox";
        };
      };
    };
}
