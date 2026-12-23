# Tests for modules/homeModules/home-manager.nix: the home-manager
# flake-parts module is loaded, and the set of exported homeModules is
# exactly what we expect (guards accidental export changes).
{ self, ... }:
{
  perSystem =
    { lib, ... }:
    {
      tests.hm-home-manager = {
        test-exported-home-modules = {
          expr = builtins.attrNames self.homeModules;
          expected = [
            "agent-harness"
            "auto-update"
            "brave"
            "brew-cask"
            "context"
            "default"
            "deskflow"
            "hammerspoon"
            "mac-app-util"
            "mail-sync"
            "mpd"
            "nix"
            "proot-home"
            "qmd-reindex"
            "rmpc"
            "secrets"
            "signing"
            "supercharged-git"
            "supercharged-shell"
            "terminal-velocity"
          ];
        };

        test-home-configurations-exist-for-registered-users = {
          expr = builtins.attrNames self.homeConfigurations;
          expected = [
            "ank@curiosity"
            "ank@ghost001"
            "ank@karkinos"
            "ank@lgspark1"
            "ank@lgspark3"
            "ank@lgspark4"
            "ank@lgspark5"
            "ank@oppy"
            "ank@rogue"
            "ank@spirit"
          ];
        };
      };
    };
}
