# The inert test (ADR-0041): the bare fixture with every module of its class imported is the
# bare fixture, the same derivation. A module that acts on import breaks this, not a machine.
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    let
      t = self.neusis.lib.tests;
      nixos = modules: (t.evalNixos { inherit modules; }).system.build.toplevel.drvPath;
      darwin = modules: (t.evalDarwin { inherit modules; }).system.build.toplevel.drvPath;
    in
    {
      tests.inert = {
        test-nixos-modules-change-nothing-until-enabled = {
          expr = nixos [ self.nixosModules.default ];
          expected = nixos [ ];
        };

        test-darwin-modules-change-nothing-until-enabled = {
          expr = darwin [ self.darwinModules.default ];
          expected = darwin [ ];
        };

        # The comparison sees a module that acts on import.
        test-a-module-that-acts-is-caught = {
          expr = nixos [ { environment.etc.acted.text = ""; } ] == nixos [ ];
          expected = false;
        };
      };
    };
}
