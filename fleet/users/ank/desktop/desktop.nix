# ank's desktop on a Mac: Hammerspoon and music (darwin-tools), and his browser.
{ self, ... }:
{
  flake.neusis.users.ank.bundles.darwin-tools =
    { ... }:
    {
      neusis.hammerspoon.enable = true;
      neusis.mpd.enable = true;
      neusis.rmpc.enable = true;
    };

  # Browsers bundle — brave with ank's extension set.
  flake.neusis.users.ank.bundles.browsers =
    { ... }:
    {
      neusis.brave = {
        enable = true;
        extensions = [
          { id = "cjpalhdlnbpafiamejdnhcphjbkeiagm"; } # ublock origin
          { id = "eimadpbcbfnmbkopoojfekhnkhdbieeh"; } # dark reader
          { id = "faeadnfmdfamenfhaipofoffijhlnkif"; } # into the black hole theme
          { id = "cdglnehniifkbagbbombnjghhcihifij"; } # kagi search
        ];
      };
    };
}
