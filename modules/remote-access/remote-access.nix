# Remote shells into a machine: sshd and eternal-terminal's server.
{ ... }:
{
  flake.systemModules.remote-access =
    { config, lib, ... }:
    {
      options.neusis.remote-access.enable = lib.mkEnableOption "sshd and the eternal-terminal server";

      config = lib.mkIf config.neusis.remote-access.enable {
        services.openssh.enable = true;
        services.eternal-terminal.enable = true;
      };
    };
}
