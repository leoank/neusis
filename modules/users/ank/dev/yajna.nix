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
  # The yajna node on every home with this bundle (yajna ADR-0049): every notebook of the
  # machine, always on, on its socket and a token-guarded loopback port (`yajna node url`).
  # Where the host sets `ank.host.yajnaHubLink`, it also holds a link to the yajna hub on
  # ghost001 (ADR-0050) with the token the hub issued for it, the home secret
  # `yajna<Name>HubToken`, through `sandhi connect` where sandhi has no TUN; and its browser's
  # client token, `yajna<Name>HubClientToken`, is at ~/.config/yajna/hub-client-token.
  flake.neusis.users.ank.bundles.yajna =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      yajna = inputs.yajna.packages.${pkgs.stdenv.hostPlatform.system}.yajna;
      h = config.ank.host;
      Name = lib.toUpper (lib.substring 0 1 config.neusis.host.name) + lib.substring 1 (-1) config.neusis.host.name;
      hubToken = "yajna${Name}HubToken";
      # this machine's browser's client token for the hub (`yajna hub token new client
      # <name> --grant …` on ghost001): open the hub once with it, `?token=$(cat <path>)`
      clientToken = "yajna${Name}HubClientToken";
      # yajna's dynamic zsh completion (subcommands, flags, the notebook's
      # IDs). The hook asks the `yajna` on PATH as you type, so generating it
      # once at build time stays right across updates and costs nothing at
      # shell start (REV-20261103-k6bx64 T1).
      zshCompletion = pkgs.runCommand "yajna-zsh-completion" { } ''
        COMPLETE=zsh ${lib.getExe yajna} > $out
      '';
    in
    {
      imports = [ inputs.yajna.homeManagerModules.node ];
      services.yajna-node = {
        enable = true;
        package = yajna;
        hub = lib.mkIf h.yajnaHubLink {
          url = "http://sandhi-ghost001.tail73031.ts.net:7465";
          tokenFile = config.age.secrets.${hubToken}.path;
          proxyCommand = lib.mkIf (!h.sandhiTun) "sandhi connect %h %p";
        };
      };
      # the token as a home secret; on darwin at a fixed path, which launchd's arguments
      # need (agenix's default is under a per-user temporary directory)
      age.secrets = lib.mkIf h.yajnaHubLink {
        ${hubToken} = {
          rekeyFile = ../../../secrets/ank + "/${hubToken}.age";
        }
        // lib.optionalAttrs pkgs.stdenv.hostPlatform.isDarwin {
          path = "${config.home.homeDirectory}/.config/yajna/hub-token";
        };
        ${clientToken} = {
          rekeyFile = ../../../secrets/ank + "/${clientToken}.age";
          path = "${config.home.homeDirectory}/.config/yajna/hub-client-token";
        };
      };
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

  # The yajna hub (yajna ADR-0050) on ghost001, where sandhi forwards leoank's port 7465 to
  # it (services/sandhi.nix): every machine's node dials it and holds a link, and a browser
  # with a client token reaches each node at /m/<node>/. Its tokens live in its state
  # directory (~/.local/state/yajna/hub): `yajna hub token new node <host>`, `… new client
  # <device> --grant <node>:<notebook>:<read|write>`, `… list`, `… revoke <id>`.
  flake.neusis.users.ank.bundles.yajna-hub =
    { pkgs, ... }:
    let
      yajna = inputs.yajna.packages.${pkgs.stdenv.hostPlatform.system}.yajna;
    in
    {
      imports = [ inputs.yajna.homeManagerModules.hub ];
      services.yajna-hub = {
        enable = true;
        package = yajna;
      };
      home.packages = [ yajna ];
    };
}
