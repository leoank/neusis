# Tests for the desktop on a server: it never suspends, and streaming is for the tailnet.
{ self, ... }:
{
  tests =
    { t, lib, ... }:
    let
      cfg = t.eval.nixos {
        modules = [
          self.nixosModules.server-desktop
          {
            neusis.server-desktop = {
              enable = true;
              streaming.enable = true;
            };
          }
        ];
      };
    in
    {
      test-does-not-suspend = {
        expr = {
          gdm = cfg.services.displayManager.gdm.autoSuspend;
          gnome = lib.hasInfix "sleep-inactive-ac-type='nothing'" cfg.services.desktopManager.gnome.extraGSettingsOverrides;
          # without it the override is dropped
          schema = map lib.getName cfg.services.desktopManager.gnome.extraGSettingsOverridePackages;
        };
        expected = {
          gdm = false;
          gnome = true;
          schema = [ "gnome-settings-daemon" ];
        };
      };

      test-streams-to-the-tailnet-only = {
        expr = {
          sunshine = cfg.services.sunshine.enable;
          who = { inherit (cfg.security.wrappers.sunshine) group permissions; };
          everywhere = lib.elem 47989 cfg.networking.firewall.allowedTCPPorts;
          tailnet = lib.elem 47989 cfg.networking.firewall.interfaces.tailscale0.allowedTCPPorts;
        };
        expected = {
          sunshine = true;
          who = {
            group = "wheel";
            permissions = "u+rx,g+x";
          };
          everywhere = false;
          tailnet = true;
        };
      };
    };
}
