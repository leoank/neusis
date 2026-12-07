{ pkgs, ... }:
{
  home.username = "kumar";
  home.homeDirectory = "/lmb/home/kumar";
  home.stateVersion = "26.05";
  manual.manpages.enable = false; # not in any cache; would build under proot
  targets.genericLinux.enable = true;
  programs.zsh = {
    enable = true;
    initContent = ''PROMPT="%m(hm)%# "'';
  };
  programs.git.enable = true;
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    # layouts per host on local disk: never a .direnv/ in a project on NFS
    stdlib = ''
      direnv_layout_dir() {
        echo "''${XDG_CACHE_HOME:-$HOME/.cache}/direnv/layouts/$(printf %s "$PWD" | sha1sum | cut -c1-40)"
      }
    '';
  };
  home.packages = [ pkgs.hello pkgs.ripgrep ];
}
