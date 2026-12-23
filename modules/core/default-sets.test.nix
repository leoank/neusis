# The inert test (ADR-0041): the bare fixture with every module of its class imported is the
# bare fixture, the same derivation. A module that acts on import breaks this, not a machine. The
# harness does the same for a flake's own modules (`flake.neusis.modules`).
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
      nixos = modules: (t.eval.nixos { inherit modules; }).system.build.toplevel.drvPath;
      home =
        modules:
        (t.eval.home {
          inherit modules;
        }).home.activationPackage.drvPath;
      darwin = modules: (t.eval.darwin { inherit modules; }).system.build.toplevel.drvPath;
      # whole systems, so evaluated once
      bareNixos = nixos [ ];
    in
    {
      test-nixos-modules-change-nothing-until-enabled = {
        expr = nixos [ self.nixosModules.default ];
        expected = bareNixos;
      };

      test-darwin-modules-change-nothing-until-enabled = {
        expr = darwin [ self.darwinModules.default ];
        expected = darwin [ ];
      };

      test-home-modules-change-nothing-until-enabled = {
        expr = home [ self.homeModules.default ];
        expected = home [ ];
      };

      # The comparison sees a module that acts on import.
      test-a-module-that-acts-is-caught = {
        expr = nixos [ { environment.etc.acted.text = ""; } ] == bareNixos;
        expected = false;
      };
    };
}
