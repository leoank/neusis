# The core is installed by `neusis.cli.enable`, on each class; an extension comes with its
# capability and brings the core.
{ self, ... }:
{
  tests =
    { t, ... }:
    {
      test-enabled-installs-the-core = {
        expr =
          let
            modules = [ { neusis.cli.enable = true; } ];
          in
          {
            nixos =
              t.hasPkg "neusis"
                (t.eval.nixos { modules = modules ++ [ self.nixosModules.cli ]; }).environment.systemPackages;
            darwin =
              t.hasPkg "neusis"
                (t.eval.darwin { modules = modules ++ [ self.darwinModules.cli ]; }).environment.systemPackages;
            home =
              t.hasPkg "neusis"
                (t.eval.home { modules = modules ++ [ self.homeModules.cli ]; }).home.packages;
          };
        expected = {
          nixos = true;
          darwin = true;
          home = true;
        };
      };
    };
}
