# Every flake.systemModules.<name> must be reachable as both
# self.nixosModules.<name> and self.darwinModules.<name>.
{ self, inputs, ... }:
{
  perSystem =
    { lib, ... }:
    let
      system = builtins.attrNames self.systemModules;
    in
    {
      tests.agnostic-re-export-all = {
        test-system-module-set = {
          expr = system;
          expected = [
            "attic"
            "auto-update"
            "build-client"
            "build-server"
            "cloudflare-tunnel"
            "disk-alert"
            "hm-system-init"
            "kanata"
            "secrets"
            "signing"
            "smb-mount"
            "tailscale"
          ];
        };

        # Imported by name and through another module, a module counts once.
        test-a-module-imported-twice-counts-once = {
          expr =
            (self.neusis.lib.tests.evalNixos {
              modules = [
                self.nixosModules.signing
                { imports = [ self.systemModules.signing ]; }
              ];
            }).neusis.signing.programs;
          expected = { };
        };

        # Two flakes that ship a module of one name: the options are declared twice.
        test-the-same-name-from-another-flake-is-an-error = {
          expr =
            let
              consumer =
                (inputs.flake-parts.lib.evalFlakeModule
                  {
                    inputs = inputs // {
                      self = inputs.self // {
                        outPath = "/a/consumer";
                      };
                    };
                  }
                  {
                    imports = [
                      ../../agnosticModules/re-export-all.nix
                      ../../agnosticModules/signing.nix
                    ];
                    systems = [ ];
                  }
                ).config.flake;
            in
            (self.neusis.lib.tests.evalNixos {
              modules = [
                self.nixosModules.signing
                consumer.nixosModules.signing
              ];
            }).neusis.signing.programs;
          expectedError.msg = "already declared";
        };

        test-re-exported-to-nixos-and-darwin = {
          expr = {
            nixos = lib.all (n: self.nixosModules ? ${n}) system;
            darwin = lib.all (n: self.darwinModules ? ${n}) system;
          };
          expected = {
            nixos = true;
            darwin = true;
          };
        };
      };
    };
}
