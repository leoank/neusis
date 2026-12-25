# `neusis notify` — one alert to ntfy and by email (Postmark API).
#
# Flake-parts module that exposes `flake.packages.<system>.neusis-notify`.
# Shared by CI (`nix run .#neusis-notify`) and the auto-update hook on
# hosts (docs/auto-update-spec.md §6.4). Channels come from the
# environment or `--env-file`; see the header of neusis-notify.sh.
#
# And `neusis-ci-mail` (ci_mail.py), which writes the email about a failed CI
# run that `.github/scripts/alert.sh` sends with it. CI alone runs it, so it
# is a package of its own and brings no python to a host.
{ ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      packages.neusis-notify = pkgs.writeShellApplication {
        name = "neusis-notify";
        runtimeInputs = [
          pkgs.curl
          pkgs.jq
        ];
        text = builtins.readFile ./neusis-notify.sh;
        meta.description = "Send one alert to ntfy and by email";
      };
      packages.neusis-ci-mail = pkgs.writers.writePython3Bin "neusis-ci-mail" { } (
        builtins.readFile ./ci_mail.py
      );
    };
}
