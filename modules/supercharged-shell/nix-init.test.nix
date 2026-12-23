# Tests for flake.homeModules.supercharged-shell
# (neusis.supercharged-shell.tools.nix-init). Enabled through the umbrella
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
              neusis.supercharged-shell.tools.nix-init = {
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
      test-enables-nix-init-with-maintainers = {
        expr = {
          on = (withTool { maintainers = [ "alice" ]; }).programs.nix-init.enable;
          maintainers = (withTool { maintainers = [ "alice" ]; }).programs.nix-init.settings.maintainers;
          defaultMaintainers = home.programs.nix-init.settings.maintainers;
          off = off.programs.nix-init.enable;
        };
        expected = {
          on = true;
          maintainers = [ "alice" ];
          defaultMaintainers = [ ];
          off = false;
        };
      };
    };
}
