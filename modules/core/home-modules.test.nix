# Tests for modules/core/home-manager.nix: the home-manager
# flake-parts module is loaded, and the set of exported homeModules is
# exactly what we expect (guards accidental export changes).
{ self, ... }:
{
  tests =
    { lib, ... }:
    {
      test-exported-home-modules = {
        expr = builtins.attrNames self.homeModules;
        expected = [
          "agent-harness"
          "auto-update"
          "brave"
          "brew-cask"
          "cli"
          "context"
          "default"
          "deskflow"
          "hammerspoon"
          "mac-app-util"
          "mail-sync"
          "mpd"
          "music"
          "nix"
          "photos"
          "proot-home"
          "qmd-reindex"
          "rmpc"
          "runner"
          "secrets"
          "signing"
          "supercharged-git"
          "supercharged-shell"
          "tailscale"
          "terminal-velocity"
        ];
      };
    };
}
