# Tests for flake.homeModules.brave: brave via programs.chromium with the
# extensions given; useHomebrew skips the package on Darwin only.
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
      brave =
        extra:
        t.eval.home {
          modules = [
            self.homeModules.brave
            {
              neusis.brave = {
                enable = true;
              }
              // extra;
            }
          ];
        };
      extension = {
        id = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa";
      };
      home = brave { extensions = [ extension ]; };
      ids = cfg: map (e: e.id) cfg.programs.chromium.extensions;
    in
    {
      test-enable-installs-brave-with-its-extensions = {
        expr = {
          on = home.programs.chromium.enable;
          pkg = lib.getName home.programs.chromium.package;
          extensions = ids home;
          args = home.programs.chromium.commandLineArgs;
          failed = t.failedAssertions home;
        };
        expected = {
          on = true;
          pkg = "brave";
          extensions = [ extension.id ];
          args = [ "--disable-features=WebRtcAllowInputVolumeAdjustment" ];
          failed = [ ];
        };
      };

      test-extra-args-are-appended = {
        expr = (brave { extraCommandLineArgs = [ "--foo" ]; }).programs.chromium.commandLineArgs;
        expected = [
          "--disable-features=WebRtcAllowInputVolumeAdjustment"
          "--foo"
        ];
      };

      test-use-homebrew-skips-the-package-on-darwin-only = {
        expr =
          let
            cfg = brave {
              useHomebrew = true;
              extensions = [ extension ];
            };
          in
          {
            stillBrave = lib.getName cfg.programs.chromium.package == "brave";
            extensionsKept = ids cfg;
          };
        expected = {
          # Darwin: the cask provides the binary; Linux: flag is ignored
          stillBrave = !pkgs.stdenv.hostPlatform.isDarwin;
          extensionsKept = [ extension.id ];
        };
      };

      test-disabled-leaves-chromium-off = {
        expr =
          (t.eval.home {
            modules = [ self.homeModules.brave ];
          }).programs.chromium.enable;
        expected = false;
      };
    };
}
