# Tests for flake.homeModules.supercharged-shell
# (neusis.supercharged-shell.tools.fzf). Enabled through the umbrella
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
              neusis.supercharged-shell.tools.fzf = {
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
      test-enables-fzf-with-bat-preview = {
        expr = {
          on = home.programs.fzf.enable;
          zsh = home.programs.fzf.enableZshIntegration;
          defaults = home.programs.fzf.defaultOptions;
          fileWidget = home.programs.fzf.fileWidget.options;
          off = off.programs.fzf.enable;
        };
        expected = {
          on = true;
          zsh = true;
          defaults = [ "--style full" ];
          fileWidget = [ "--preview='bat --color=always {}'" ];
          off = false;
        };
      };

      # An empty command leaves Ctrl-R unbound in fzf, for atuin.
      test-leaves-ctrl-r-to-atuin = {
        expr = map (m: m.programs.fzf.historyWidget.command) [
          home
          (t.eval.home {
            modules = [
              self.homeModules.supercharged-shell
              {
                neusis.supercharged-shell.tools = {
                  fzf.enable = true;
                  atuin.enable = true;
                };
              }
            ];
          })
        ];
        expected = [
          null
          ""
        ];
      };

      test-options-are-overridable = {
        expr = (withTool { defaultOptions = [ "--height 40%" ]; }).programs.fzf.defaultOptions;
        expected = [ "--height 40%" ];
      };
    };
}
