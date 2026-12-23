# Tests for flake.homeModules.terminal-velocity
# (neusis.terminal-velocity.tools.mosh), through the umbrella import.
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
              neusis.terminal-velocity.tools.mosh = {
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
      test-installs-mosh = {
        expr = {
          on = t.hasPkg "mosh" home.home.packages;
          off = t.hasPkg "mosh" off.home.packages;
        };
        expected = {
          on = true;
          off = false;
        };
      };
    };
}
