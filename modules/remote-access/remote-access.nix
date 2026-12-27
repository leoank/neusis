# Remote shells into a machine: sshd and eternal-terminal's server.
{ ... }:
{
  flake.systemModules.remote-access =
    {
      _class,
      config,
      lib,
      ...
    }:
    {
      options.neusis.remote-access.enable = lib.mkEnableOption "sshd and the eternal-terminal server";

      config = lib.mkIf config.neusis.remote-access.enable (
        {
          services.openssh.enable = true;
          services.eternal-terminal.enable = true;
        }
        # nix-darwin starts the server straight from the store, which at boot is not mounted yet:
        # launchd fails the job with EX_CONFIG and does not try again. Wait for the store first.
        // lib.optionalAttrs (_class == "darwin") {
          launchd.daemons.eternal-terminal.serviceConfig.ProgramArguments = lib.mkBefore [
            "/bin/sh"
            "-c"
            ''/bin/wait4path /nix/store && exec "$0" "$@"''
          ];
        }
      );
    };
}
