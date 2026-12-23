# ank's desktop on a Mac: Hammerspoon and music (darwin-tools), and his browser.
{ self, ... }:
{
  flake.neusis.users.ank.hmBundles.darwin-tools =
    { ... }:
    {
      neusis.hammerspoon.enable = true;
      neusis.mpd.enable = true;
      neusis.rmpc.enable = true;
    };

  # Browsers bundle — brave with ank's extension set.
  flake.neusis.users.ank.hmBundles.browsers =
    { ... }:
    {
      neusis.brave.enable = true;
    };
}
