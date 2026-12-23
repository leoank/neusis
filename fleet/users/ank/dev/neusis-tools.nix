# neusis's own tools in ank's homes: kalam (the editor), the CLI and comin-watch.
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
  # neusis CLI — this flake's own package; added here (not in
  # _packages.nix) because `self` is only in scope at the flake-parts level.
  flake.neusis.users.ank.bundles.neusis-cli =
    { pkgs, ... }:
    {
      neusis.auto-update.watch.enable = true;
      home.packages = [
        self.packages.${pkgs.stdenv.hostPlatform.system}.neusis
      ];
    };
}
