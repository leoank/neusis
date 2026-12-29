# Neusis brave-browser home-manager module.
#
# Wraps `programs.chromium` with brave as the underlying package
# and the extensions listed in `extensions`. Per-platform notes:
#
#   * Linux  — `programs.chromium` installs brave-browser-bin from
#              nixpkgs and writes its preferences/extensions config
#              the standard way.
#   * Darwin — home-manager's chromium module CAN install brave on
#              macOS via the same package, but most macOS users
#              prefer the homebrew cask. The module just installs
#              the package + writes prefs; if you want the cask,
#              flip `useHomebrew = true` and add `brave-browser` to
#              the system's `homebrew.casks` list.
#
# `settings` is what Brave's own settings page would write. Brave reads no such file of ours: it
# keeps them in each profile's `Preferences`, which it writes back while it runs. So they are
# merged in while Brave is closed, and Brave keeps them (EXP-20261229-1d6eyb): on Linux by the
# wrapper, before each start; on Darwin, where the app is opened without one, by a job at login
# and each time Brave quits, when it removes its `SingletonLock`.
{ ... }:
{
  flake.homeModules.brave =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.brave;
      inherit (pkgs.stdenv.hostPlatform) isDarwin isLinux;

      dataDir =
        if isDarwin then
          "${config.home.homeDirectory}/Library/Application Support/BraveSoftware/Brave-Browser"
        else
          "${config.xdg.configHome}/BraveSoftware/Brave-Browser";

      applySettings = pkgs.writeShellApplication {
        name = "neusis-brave-settings";
        runtimeInputs = [
          pkgs.coreutils
          pkgs.jq
        ];
        text = ''
          dir=''${1:?the data directory of Brave}
          settings=${pkgs.writeText "brave-settings.json" (builtins.toJSON cfg.settings)}

          # the lock is a link to <host>-<pid>; one left by a crash names a process that is gone
          running() {
            local lock
            lock=$(readlink "$dir/SingletonLock") && kill -0 "''${lock##*-}" 2>/dev/null
          }

          running && exit 0
          mkdir -p "$dir/Default"
          for profile in "$dir/Default" "$dir/Profile "*; do
            [ -d "$profile" ] || continue
            prefs=$profile/Preferences
            [ -e "$prefs" ] || (umask 077 && echo '{}' >"$prefs")
            new=$(mktemp "$prefs.XXXXXX")
            if ! jq -c --slurpfile s "$settings" '. * $s[0]' "$prefs" >"$new"; then
              echo "left alone, not JSON: $prefs" >&2
              rm -f "$new"
            elif [ "$(jq -cS . "$prefs")" = "$(jq -cS . "$new")" ]; then
              rm -f "$new"
            elif running; then # started since
              rm -f "$new"
              exit 0
            else
              mv -f "$new" "$prefs"
              echo "applied to $prefs" >&2
            fi
          done
        '';
      };

      # Linux: applied before each start, by whatever starts it. home-manager overrides the
      # package to give it the command line.
      braveWithSettings = lib.makeOverridable (
        args:
        let
          brave = pkgs.brave.override args;
        in
        pkgs.symlinkJoin {
          inherit (brave) pname version meta;
          paths = [ brave ];
          postBuild = ''
            rm "$out/bin/brave"
            cat >"$out/bin/brave" <<'EOF'
            #!${pkgs.runtimeShell}
            ${lib.getExe applySettings} ${lib.escapeShellArg dataDir} || true
            exec ${brave}/bin/brave "$@"
            EOF
            chmod +x "$out/bin/brave"
            for entry in "$out"/share/applications/*.desktop; do
              sed --in-place=.old "s|${brave}/bin/brave|$out/bin/brave|" "$entry"
              rm "$entry.old"
            done
          '';
        }
      ) { };
    in
    {
      options.neusis.brave = {
        enable = lib.mkEnableOption ''
          brave browser (via `programs.chromium`)
        '';

        useHomebrew = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            On Darwin, prefer the homebrew cask over the nixpkgs
            package. If true, this module skips installing brave
            via home-manager and only writes the extensions /
            preferences — the cask must be in your system's
            `homebrew.casks` list separately.
          '';
        };

        extensions = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options.id = lib.mkOption {
                type = lib.types.str;
                description = "Chrome Web Store extension ID (32 chars).";
              };
            }
          );
          default = [ ];
          description = "Extensions to install.";
        };

        extraCommandLineArgs = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Extra flags passed to the brave binary.";
        };

        settings = lib.mkOption {
          type = lib.types.attrsOf lib.types.anything;
          default = { };
          example = {
            brave.tabs.vertical_tabs_enabled = true;
            brave.new_tab_page.clock_format = "h24";
          };
          description = ''
            Settings merged into the `Preferences` of every profile while Brave is closed, by
            their names there (`brave://prefs-internals`). A change made in Brave to one of
            them lasts until its next start. The few that Brave signs (home page, start-up pages,
            search engine) cannot be set here: it resets them.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        programs.chromium = {
          enable = true;

          # On Darwin with `useHomebrew = true`, skip the package
          # so home-manager only manages preferences. The cask
          # provides the binary.
          package = lib.mkIf (!(pkgs.stdenv.hostPlatform.isDarwin && cfg.useHomebrew)) (
            if isLinux && cfg.settings != { } then braveWithSettings else pkgs.brave
          );

          inherit (cfg) extensions;

          commandLineArgs = [
            # macOS audio: stops brave from auto-adjusting input
            # volume during meetings, which can collide with other
            # apps' VAD settings.
            "--disable-features=WebRtcAllowInputVolumeAdjustment"
          ]
          ++ cfg.extraCommandLineArgs;
        };

        launchd.agents.neusis-brave-settings = lib.mkIf (isDarwin && cfg.settings != { }) {
          enable = true;
          config = {
            ProgramArguments = [
              (lib.getExe applySettings)
              dataDir
            ];
            RunAtLoad = true;
            WatchPaths = [ "${dataDir}/SingletonLock" ];
            StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/neusis-brave-settings.log";
          };
        };
      };
    };
}
