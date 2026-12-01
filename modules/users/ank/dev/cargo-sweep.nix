# cargo-sweep for ank: once a day, remove the build artifacts in every Rust project's
# target/ under ~/workspace that no build has used for 14 days. Nothing else ever trims a
# target/, and rogue's grew to ~93 GiB (saarthi's alone 67 GiB, 2026-11-27). A sweep takes
# seconds; cargo-sweep calls `cargo metadata`, so cargo is on the job's PATH.
{ ... }:
{
  flake.neusis.users.ank.hmBundles.cargo-sweep =
    { config, pkgs, ... }:
    let
      log = "${config.home.homeDirectory}/Library/Logs/cargo-sweep.log";
    in
    {
      launchd.agents.cargo-sweep = {
        enable = true;
        config = {
          ProgramArguments = [
            "${pkgs.cargo-sweep}/bin/cargo-sweep"
            "sweep"
            "--recursive"
            "--time"
            "14"
            "${config.home.homeDirectory}/workspace"
          ];
          EnvironmentVariables.PATH = "${pkgs.cargo}/bin:/usr/bin:/bin";
          StartCalendarInterval = [
            {
              Hour = 13;
              Minute = 0;
            }
          ];
          ProcessType = "Background";
          LowPriorityIO = true;
          StandardOutPath = log;
          StandardErrorPath = log;
        };
      };
    };
}
