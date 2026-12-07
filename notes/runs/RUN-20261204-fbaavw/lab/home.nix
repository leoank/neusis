# A stock home: nothing here knows about the shared NFS home (EXP-20261204-fb3e1p).
{ pkgs, lib, ... }:
{
  home.username = "kumar";
  home.homeDirectory = "/lmb/home/kumar";
  home.stateVersion = "26.05";
  manual.manpages.enable = false; # not in any cache; would build under proot
  targets.genericLinux.enable = true;
  programs.zsh = {
    enable = true;
    dotDir = "/lmb/home/kumar"; # the classic ~/.zshrc, as most homes have it
    initContent = ''PROMPT="%m(hm)%# "'';
  };
  programs.git.enable = true;
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    stdlib = ''
      direnv_layout_dir() {
        echo "''${XDG_CACHE_HOME:-$HOME/.cache}/direnv/layouts/$(printf %s "$PWD" | sha1sum | cut -c1-40)"
      }
    '';
  };
  home.packages = [ pkgs.hello ];
  # The one proot concession: activation inside proot still reaches the spark's real user
  # systemd over the session bus (attempt 1 reloaded it and tried to start agenix.service there).
  # The launcher mounts agenix itself, so home-manager never talks to the host's systemd.
  home.activation.reloadSystemd = lib.mkForce (lib.hm.dag.entryAfter [ "linkGeneration" ] "");
  # a dummy secret, encrypted on rogue to this spark's throwaway key
  age.identityPaths = [ "/ssd/kumar/.neusis-exp-key/key" ];
  age.secrets.dummy.file = ./dummy.age;
}
