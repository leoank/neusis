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
      inherit (pkgs.stdenv.hostPlatform) isDarwin;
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
      withSettings = brave { settings.brave.tabs.vertical_tabs_enabled = true; };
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

      # Darwin: a job at login and when Brave quits, which removes the lock it watches. Linux:
      # Brave's own wrapper, so no job.
      test-settings-are-merged-while-brave-is-closed = {
        expr =
          let
            package = withSettings.programs.chromium.finalPackage;
            job = withSettings.launchd.agents.neusis-brave-settings.config;
          in
          {
            isBrave = lib.getName package;
            wraps = lib.hasInfix "neusis-brave-settings" (package.buildCommand or "");
            job = lib.optionals (withSettings.launchd.agents ? neusis-brave-settings) [
              job.RunAtLoad
              job.WatchPaths
            ];
            withoutSettings = home.launchd.agents ? neusis-brave-settings;
          };
        expected = {
          isBrave = "brave";
          wraps = !isDarwin;
          job = lib.optionals isDarwin [
            true
            [
              "${home.home.homeDirectory}/Library/Application Support/BraveSoftware/Brave-Browser/SingletonLock"
            ]
          ];
          withoutSettings = false;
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
