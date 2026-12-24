# neusis's own tools in ank's homes: kalam (the editor), and the CLI.
{ self, ... }:
{
  # Creating home manager feature bundles
  # bundles can be named anything and need not match one to one with a machine
  flake.neusis.users.ank.bundles.kalam-ide =
    { pkgs, ... }:
    {
      home.packages = [
        self.packages.${pkgs.stdenv.hostPlatform.system}.kalam
      ];
    };
  flake.neusis.users.ank.bundles.neusis-cli = {
    neusis.cli.enable = true;
  };
}
