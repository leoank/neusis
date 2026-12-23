# ank's terminal: git, terminals and multiplexers, the shell tools, and his zsh.
{ self, ... }:
{
  flake.neusis.users.ank.hmBundles.terminal-life =
    { config, ... }:
    {
      imports = [
        self.homeModules.supercharged-git
        self.homeModules.supercharged-shell
        self.homeModules.terminal-velocity
        self.neusis.users.ank.hmBundles.zsh
      ];

      # enable git
      neusis.supercharged-git = {
        enable = true;
        userName = "Ankur Kumar";
        userEmail = "ank@leoank.me";
        signCommits = true;
        tools = {
          gh.enable = true;
          gh-dash.enable = false;
          mergiraf.enable = true;
          multi-account = { };
          act.enable = true;
          bootstrap-repos = {
            enable = true;
            location = "${config.home.homeDirectory}/workspace/repos";
            repos = [
              {
                url = "git@github.com:leoank/neusis";
                dest = "leoank/neusis";
              }
              {
                url = "git@github.com:leoank/yajna";
                dest = "leoank/yajna";
              }
              {
                url = "git@github.com:leoank/saarthi";
                dest = "leoank/saarthi";
              }
              # private: the lab notebook, cloned with ank's key like the rest
              {
                url = "git@github.com:leoank/manthan";
                dest = "leoank/manthan";
              }
              {
                url = "git@github.com:leoank/anvesana";
                dest = "leoank/anvesana";
              }
              {
                url = "git@github.com:nixos/nixpkgs";
                # Around ~3GB as of june 2026, so only cloning with depth 1
                extraGitArgs = [
                  "--depth"
                  "1"
                ];
              }
            ];
          };
          delta.enable = true;
          lazygit.enable = true;

          # pre-commit related
          pre-commit = {
            enable = true;
            autoInstall = false;
          };
          commitizen.enable = true;
          gitleaks.enable = true;
        };
      };

      # enable terminals and multiplexers
      neusis.terminal-velocity = {
        enable = true;
        tools = {
          wezterm.enable = true;
          kitty = {
            enable = true;
            # kitty_mod is ctrl+shift; select_tab is kitty's built-in tab picker
            keybindings = {
              "kitty_mod+space" = "select_tab";
              "kitty_mod+a" = "goto_tab -1";
              # sessions, under the kitty_mod+m prefix (free among kitty's defaults); saved
              # sessions live in ~/.config/kitty/sessions
              "kitty_mod+m>s" = "save_as_session --save-only --base-dir ~/.config/kitty/sessions";
              "kitty_mod+m>w" = "save_as_session --save-only .";
              "kitty_mod+m>o" = "goto_session ~/.config/kitty/sessions";
              "kitty_mod+m>m" = "goto_session";
              "kitty_mod+m>a" = "goto_session -1";
              "kitty_mod+m>q" = "close_session";
            };
          };
          tmux.enable = true;
        };
      };

      # enable shell utils
      neusis.supercharged-shell = {
        enable = true;
        tools = {
          yazi.enable = true;
          direnv.enable = true;
          fzf.enable = true;
          nix-your-shell.enable = true;
          nix-init = {
            enable = true;
            maintainers = [ "ank" ];
          };
          zoxide.enable = true;
          atuin.enable = true;
        };
      };
    };
}
