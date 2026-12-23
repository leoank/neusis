# Tests for flake.homeModules.terminal-velocity
# (neusis.terminal-velocity.tools.eternal-terminal), through the umbrella import.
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
              neusis.terminal-velocity.tools.eternal-terminal = {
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
      test-installs-et = {
        expr = {
          on = t.hasPkg "eternal-terminal" home.home.packages;
          off = t.hasPkg "eternal-terminal" off.home.packages;
        };
        expected = {
          on = true;
          off = false;
        };
      };
    };
}
