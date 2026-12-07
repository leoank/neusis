# The shared LMB home (EXP-20261204-ez0kmz): every file home-manager writes lives under
# ~/<root>/hosts/<host>/, so nothing reaches the other LMB machines, which mount the same home.
{ config, lib, ... }:
let
  cfg = config.neusis.sharedHome;
  rel = "${cfg.root}/hosts/${cfg.host}";
  abs = "${config.home.homeDirectory}/${rel}";
  # allowed: the host's directory in the home, and the cache on the spark's local disk
  inside = t: lib.hasPrefix "${rel}/" t || lib.hasPrefix "${config.xdg.cacheHome}/" t;
  outside = lib.filter (t: !inside t) (
    lib.mapAttrsToList (_: f: f.target) (lib.filterAttrs (_: f: f.enable) config.home.file)
  );
in
{
  options.neusis.sharedHome = {
    host = lib.mkOption { type = lib.types.str; };
    root = lib.mkOption { type = lib.types.str; default = ".neusis"; };
  };
  config = {
    xdg.enable = true;
    xdg.configHome = "${abs}/config";
    xdg.dataHome = "${abs}/data";
    xdg.stateHome = "${abs}/state";
    xdg.cacheHome = "/ssd/${config.home.username}/proot-exp/store-termux/cache";
    nix.assumeXdg = true; # the profile in xdg.stateHome, matching the launcher's NIX_CONFIG
    programs.zsh.dotDir = "${config.xdg.configHome}/zsh"; # the launcher exports ZDOTDIR
    home.file.".zshenv".enable = lib.mkDefault false; # home-manager's top-level ZDOTDIR shim
    assertions = [
      {
        assertion = outside == [ ];
        message = "shared home: files outside ~/${rel}: ${lib.concatStringsSep ", " outside}";
      }
    ];
  };
}
