# Tests for flake.homeModules.supercharged-shell
# (neusis.supercharged-shell.tools.yazi). Enabled through the umbrella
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
              neusis.supercharged-shell.tools.yazi = {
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
      test-enables-yazi-with-yy-wrapper-and-toggle-pane = {
        expr = {
          on = home.programs.yazi.enable;
          wrapper = home.programs.yazi.shellWrapperName;
          zsh = home.programs.yazi.enableZshIntegration;
          bash = home.programs.yazi.enableBashIntegration;
          hidden = home.programs.yazi.settings.mgr.show_hidden;
          previewMax = home.programs.yazi.settings.preview.max_width;
          keymap = map (k: k.run) home.programs.yazi.keymap.mgr.prepend_keymap;
          # plugins.<name> is a { package; settings; setup; } submodule
          plugin = lib.getName home.programs.yazi.plugins.toggle-pane.package;
          off = off.programs.yazi.enable;
          failed = t.failedAssertions home;
        };
        expected = {
          on = true;
          wrapper = "yy";
          zsh = true;
          bash = true;
          hidden = true;
          previewMax = 2000;
          keymap = [ "plugin toggle-pane max-preview" ];
          plugin = "toggle-pane.yazi";
          off = false;
          failed = [ ];
        };
      };

      test-package-is-overridable = {
        expr = lib.getName (withTool { package = pkgs.hello; }).programs.yazi.package;
        expected = "hello";
      };
    };
}
