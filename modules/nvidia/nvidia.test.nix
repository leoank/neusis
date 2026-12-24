# Tests for NVIDIA's driver: the branch is the one asked for, and a machine that only computes has
# none of the display's parts.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      eval =
        nvidia:
        (t.eval.nixos {
          modules = [
            self.nixosModules.nvidia
            {
              neusis.nvidia = {
                enable = true;
                branch = "dc_580";
              }
              // nvidia;
            }
          ];
        });
      of = cfg: {
        inherit (cfg.hardware.nvidia) nvidiaSettings nvidiaPersistenced open;
        modesetting = cfg.hardware.nvidia.modesetting.enable;
        release = lib.versions.major cfg.hardware.nvidia.package.version;
      };
    in
    {
      test-headless-has-no-display-parts = {
        expr = of (eval { });
        expected = {
          nvidiaSettings = false;
          nvidiaPersistenced = true;
          open = false;
          modesetting = false;
          release = "580";
        };
      };

      test-with-a-desktop = {
        expr = of (eval {
          headless = false;
        });
        expected = {
          nvidiaSettings = true;
          nvidiaPersistenced = false;
          open = false;
          modesetting = true;
          release = "580";
        };
      };

      test-cuda-is-asked-for = {
        expr = map (c: lib.filterAttrs (n: _: lib.hasPrefix "cuda" n) (eval { cuda = c; }).nixpkgs.config) [
          { }
          {
            enable = true;
            capabilities = [ "9.0" ];
          }
        ];
        expected = [
          { }
          {
            cudaSupport = true;
            cudaCapabilities = [ "9.0" ];
          }
        ];
      };
    };
}
