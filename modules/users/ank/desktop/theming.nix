# ank's theming bundle — stylix system theme + wallpaper.
#
# Centralized colour scheme + fonts + image. stylix wires the
# scheme into anything that lists itself in `targets` (here:
# wezterm). Other consumers (kitty, lualine via catppuccin, gtk,
# etc.) opt in by enabling their `targets.X.enable`.
#
# Wallpaper lives in `_assets/wallpaper.jpg` — the `_` prefix
# keeps `import-tree` from interpreting it as a flake-parts module.
{ self, ... }:
{
  flake-file.inputs.stylix = {
    url = "github:danth/stylix/release-26.11";
    inputs.nixpkgs.follows = "nixpkgs";
  };

  flake.neusis.users.ank.hmBundles.theming =
    {
      config,
      lib,
      pkgs,
      inputs,
      ...
    }:
    {
      imports = [ inputs.stylix.homeModules.stylix ];

      # stylix reloads GNOME Shell's User Themes extension whenever its shell theme changes,
      # and fails the activation when the running shell has not loaded the extension: a
      # Wayland session finds a newly installed one only at the next login, so the deploy
      # that first installed it failed (comin on curiosity, 2026-12-03). Reload only an
      # extension the shell knows; otherwise stylix's autostart entry enables it at login.
      # The mkIf guards the whole entry: guarding only `onChange` still declares the file,
      # sourceless on darwin, which fails rogue's evaluation.
      xdg.dataFile = lib.mkIf config.stylix.targets.gnome.enable {
        "themes/Stylix/gnome-shell/gnome-shell.css".onChange =
          let
            ext = pkgs.gnomeExtensions.user-themes.passthru.extensionUuid;
          in
          lib.mkForce ''
            ge=/run/current-system/sw/bin/gnome-extensions
            if [ -x "$ge" ] && "$ge" info ${ext} >/dev/null 2>&1; then
              "$ge" disable ${ext} && "$ge" enable ${ext} \
                || echo "stylix: could not reload ${ext}" >&2
            else
              echo "stylix: GNOME Shell has not loaded ${ext}; the shell theme applies at the next login" >&2
            fi
          '';
      };

      # On Linux fontconfig only sees the fonts stylix puts in home.packages, and
      # applies its default families, with home-manager's fontconfig on.
      fonts.fontconfig.enable = pkgs.stdenv.hostPlatform.isLinux;

      # stylix names its theme in OpenCode 1's tui.json; OpenCode 2 reads cli.json.
      programs.opencode = {
        tui = lib.mkForce { };
        cli.theme.name = "stylix";
      };

      stylix = {
        enable = true;

        # Terminal opacity at the system level — wezterm honours this
        # via the target below; kitty manages its own opacity in our
        # terminal-velocity tool config if you want translucency there.
        opacity.terminal = 0.8;

        # Which apps stylix should style. The desktop-env bits only on
        # Linux (curiosity's GNOME): wallpaper, dark scheme, fonts and the
        # shell theme through dconf, and GTK 3/4 colours; rogue is darwin.
        targets = {
          gnome.enable = pkgs.stdenv.hostPlatform.isLinux;
          gtk.enable = pkgs.stdenv.hostPlatform.isLinux;
          wezterm.enable = true;
          # tmux off — let our tmux config own its colors.
          tmux.enable = false;
        };

        # base16 colour scheme. "evenok-dark" from nixpkgs's
        # base16-schemes — feels cooler than catppuccin while
        # still working with most syntax themes.
        base16Scheme = "${pkgs.base16-schemes}/share/themes/evenok-dark.yaml";

        fonts = {
          monospace = {
            package = pkgs.nerd-fonts.iosevka-term;
            name = "IosevkaTerm Nerd Font Mono";
          };
          sansSerif = {
            package = pkgs.nerd-fonts.iosevka;
            name = "Iosevka Nerd Font";
          };
          serif = {
            package = pkgs.nerd-fonts.iosevka-term-slab;
            name = "Iosevka Nerd Font";
          };
          emoji = {
            package = pkgs.noto-fonts-color-emoji;
            name = "Noto Color Emoji";
          };
          sizes = {
            applications = 13;
            desktop = 13;
            popups = 13;
            terminal = 13;
          };
        };

        polarity = "dark";
        image = ./_assets/wallpaper.jpg;
      };
    };
}
