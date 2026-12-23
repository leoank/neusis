# Tests for flake.homeModules.supercharged-shell
# (neusis.supercharged-shell.tools.direnv). Enabled through the umbrella
# import but without the umbrella's own `enable` — tools are independent.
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

      withTool =
        extra:
        t.eval.home {
          modules = [
            self.homeModules.supercharged-shell
            {
              neusis.supercharged-shell.tools.direnv = {
                enable = true;
              }
              // extra;
            }
          ];
        };

      home = withTool { };
      off = t.eval.home {
        modules = [ self.homeModules.supercharged-shell ];
      };
    in
    {
      test-enables-direnv-with-nix-direnv = {
        expr = {
          on = home.programs.direnv.enable;
          nixDirenv = home.programs.direnv.nix-direnv.enable;
          zsh = home.programs.direnv.enableZshIntegration;
          off = off.programs.direnv.enable;
        };
        expected = {
          on = true;
          nixDirenv = true;
          zsh = true;
          off = false;
        };
      };
    };
}
