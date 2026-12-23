# `comin-watch` for a home on a machine that comin updates: `neusis.auto-update.watch`.
{ ... }:
{
  flake.homeModules.auto-update =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # `comin-watch`: follow this machine's comin builds live in nix-output-monitor.
      # comin runs `nix build -L`, whose plain lines nom reads into its build graph;
      # it logs to /var/log/comin.log on Darwin and to the journal on NixOS. Starts at
      # the end of the log (the build under way); Ctrl-C to leave. Over ssh:
      # `ssh -t <host> comin-watch`.
      cominWatch = pkgs.writeShellApplication {
        name = "comin-watch";
        runtimeInputs = [ pkgs.nix-output-monitor ];
        text = ''
          if [ "$(uname)" = Darwin ]; then
            tail -n0 -F /var/log/comin.log | nom
          else
            journalctl -u comin -f -n0 -o cat | nom
          fi
        '';
      };
    in
    {
      options.neusis.auto-update.watch.enable =
        lib.mkEnableOption "`comin-watch`, which follows the machine's comin builds live in nix-output-monitor";

      config.home.packages = lib.mkIf config.neusis.auto-update.watch.enable [ cominWatch ];
    };
}
