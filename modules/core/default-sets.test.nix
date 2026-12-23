# The inert test (ADR-0041): the bare fixture with every module of its class imported is the
# bare fixture, the same derivation. A module that acts on import breaks this, not a machine.
{ self, ... }:
{
  perSystem =
    { lib, testPkgs, ... }:
    let
      t = self.neusis.lib.tests;
      nixos = modules: (t.evalNixos { inherit modules; }).system.build.toplevel.drvPath;
      home =
        modules:
        (t.evalHm {
          pkgs = testPkgs;
          inherit modules;
        }).home.activationPackage.drvPath;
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

        test-home-modules-change-nothing-until-enabled = {
          expr = home [ self.homeModules.default ];
          expected = home [ ];
        };

        # and so do the flake's own, which the builders import beside them (flake.neusis.modules)
        test-this-flakes-modules-change-nothing-until-enabled = {
          expr = {
            nixos = nixos (lib.attrValues self.neusis.modules.nixos) == nixos [ ];
            darwin = darwin (lib.attrValues self.neusis.modules.darwin) == darwin [ ];
            home = home (lib.attrValues self.neusis.modules.home) == home [ ];
          };
          expected = {
            nixos = true;
            darwin = true;
            home = true;
          };
        };

        # The comparison sees a module that acts on import.
        test-a-module-that-acts-is-caught = {
          expr = nixos [ { environment.etc.acted.text = ""; } ] == nixos [ ];
          expected = false;
        };
      };
    };
}
