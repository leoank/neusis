# Tests for flake.homeModules.terminal-velocity
# (neusis.terminal-velocity.tools.zellij), through the umbrella import.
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
            self.homeModules.terminal-velocity
            { neusis.terminal-velocity.enable = true; }
            {
              neusis.terminal-velocity.tools.zellij = {
                enable = true;
              }
              // extra;
            }
          ];
        };

      home = withTool { };
      off = t.eval.home {
        modules = [
          self.homeModules.terminal-velocity
          { neusis.terminal-velocity.enable = true; }
        ];
      };
    in
    {
      test-enables-zellij-with-bundled-kdl-files = {
        expr = {
          on = home.programs.zellij.enable;
          theme = home.programs.zellij.settings.theme;
          mode = home.programs.zellij.settings.default_mode;
          zsh = home.programs.zellij.enableZshIntegration;
          config = baseNameOf (toString home.xdg.configFile."zellij/config.kdl".source);
          layout = baseNameOf (toString home.xdg.configFile."zellij/layouts/default.kdl".source);
          off = off.programs.zellij.enable;
          failed = t.failedAssertions home;
        };
        expected = {
          on = true;
          theme = "gruvbox-dark";
          mode = "locked";
          zsh = false;
          config = "config.kdl";
          layout = "layout.kdl";
          off = false;
          failed = [ ];
        };
      };

      test-null-paths-skip-the-files = {
        expr =
          let
            cfg = withTool {
              configFile = null;
              defaultLayout = null;
              settings = { };
            };
          in
          {
            config = cfg.xdg.configFile ? "zellij/config.kdl";
            layout = cfg.xdg.configFile ? "zellij/layouts/default.kdl";
          };
        expected = {
          config = false;
          layout = false;
        };
      };
    };
}
