# A desktop on a machine that is also a server: GNOME that never puts the machine to sleep, sound,
# and with `streaming` a Sunshine that Moonlight connects to.
{ ... }:
{
  flake.nixosModules.server-desktop =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.server-desktop;
    in
    {
      options.neusis.server-desktop = {
        enable = lib.mkEnableOption "GNOME and sound on a server, without suspending it";
        streaming.enable = lib.mkEnableOption "Sunshine, which streams an administrator's desktop, on the tailnet only";
      };

      config = lib.mkIf cfg.enable {
        services.displayManager.gdm = {
          enable = true;
          autoSuspend = false;
        };
        services.desktopManager.gnome = {
          enable = true;
          # GNOME tells everyone that the machine will suspend, even where the target is off. An
          # override of a schema that is not in this list is dropped without a word.
          extraGSettingsOverridePackages = [ pkgs.gnome-settings-daemon ];
          extraGSettingsOverrides = ''
            [org.gnome.settings-daemon.plugins.power]
            sleep-inactive-ac-type='nothing'
            sleep-inactive-battery-type='nothing'
          '';
        };

        services.pulseaudio.enable = false;
        security.rtkit.enable = true;
        services.pipewire = {
          enable = true;
          alsa.enable = true;
          alsa.support32Bit = config.nixpkgs.hostPlatform.isx86_64;
          pulse.enable = true;
        };

        services.sunshine = lib.mkIf cfg.streaming.enable {
          enable = true;
          # to capture a screen under Wayland
          capSysAdmin = true;
          openFirewall = false;
        };
        # The program that may capture the screen, whoever is sitting at it: on a machine with other
        # users it is not for everyone who can run a program.
        security.wrappers.sunshine = lib.mkIf cfg.streaming.enable {
          group = lib.mkForce "wheel";
          permissions = "u+rx,g+x";
        };
        # Sunshine's ports, from its default base port
        networking.firewall.interfaces.tailscale0 = lib.mkIf cfg.streaming.enable {
          allowedTCPPorts = [
            47984
            47989
            47990
            48010
          ];
          allowedUDPPorts = [
            47998
            47999
            48000
            48002
            48010
          ];
        };
      };
    };
}
