# Tests for flake.homeModules.supercharged-shell
# (neusis.supercharged-shell.tools.television). Enabled through the umbrella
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
              neusis.supercharged-shell.tools.television = {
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
      test-enables-television-without-zsh-keys = {
        expr = {
          on = home.programs.television.enable;
          pkg = lib.getName home.programs.television.package;
          zsh = home.programs.television.enableZshIntegration;
          off = off.programs.television.enable;
          failed = t.failedAssertions home;
        };
        expected = {
          on = true;
          pkg = "television";
          # off by default: fzf owns Ctrl-R / Ctrl-T
          zsh = false;
          off = false;
          failed = [ ];
        };
      };

      test-package-and-zsh-are-overridable = {
        expr =
          let
            cfg = withTool {
              package = pkgs.hello;
              enableZshIntegration = true;
            };
          in
          {
            pkg = lib.getName cfg.programs.television.package;
            zsh = cfg.programs.television.enableZshIntegration;
          };
        expected = {
          pkg = "hello";
          zsh = true;
        };
      };
    };
}
