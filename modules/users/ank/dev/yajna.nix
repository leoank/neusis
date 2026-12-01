{ inputs, ... }:
{
  # yajna.nix — the lab notebook CLI and its Neovim plugin, from
  # github:leoank/yajna (packages.yajna, packages.yajna-nvim). Its flake
  # pins nixpkgs-unstable, so point it at ours to dedup the closure.
  flake-file.inputs = {
    yajna = {
      url = "github:leoank/yajna";
      inputs.nixpkgs.follows = "nixpkgs-unstable";
    };
  };
  flake.neusis.users.ank.hmBundles.yajna =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      yajna = inputs.yajna.packages.${pkgs.stdenv.hostPlatform.system}.yajna;
      # yajna's dynamic zsh completion (subcommands, flags, the notebook's
      # IDs). The hook asks the `yajna` on PATH as you type, so generating it
      # once at build time stays right across updates and costs nothing at
      # shell start (REV-20261103-k6bx64 T1).
      zshCompletion = pkgs.runCommand "yajna-zsh-completion" { } ''
        COMPLETE=zsh ${lib.getExe yajna} > $out
      '';
    in
    {
      home.packages = [ yajna ];
      # initContent runs after compinit (oh-my-zsh.sh, or completionInit
      # without it), which compdef needs
      programs.zsh.initContent = lib.mkIf config.programs.zsh.enable "source ${zshCompletion}";
      # The per-user yajna config (ADR-0032 in yajna): the notebooks on this
      # home, by namespace, so `--in manthan` etc. work from anywhere; outside
      # any notebook, `yajna log` and `yajna todo` write to manthan. Pinned
      # entries win over yajna's own record of where it has run.
      xdg.configFile."yajna/config.toml".text = ''
        default = "manthan"

        [repos]
        manthan = "${config.home.homeDirectory}/workspace/chaos/manthan/main"
        saarthi = "${config.home.homeDirectory}/workspace/repos/leoank/saarthi/main"
        sandhi = "${config.home.homeDirectory}/workspace/repos/leoank/sandhi/main"
        yajna = "${config.home.homeDirectory}/workspace/chaos/yajna/main"
      '';
    };
}
