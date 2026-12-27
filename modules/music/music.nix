# `neusis music`: a library of songs and the card of a music player, one way per command, and their
# tags and covers (ADR-0055).
{ self, ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      packages.neusis-music = import ../cli/_package.nix { inherit pkgs; } {
        program = "music";
        name = "neusis-music";
        description = "A library of songs, and the card of a music player";
      };
    };

  flake.homeModules.music =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.music;
    in
    {
      imports = [ self.homeModules.cli ];

      options.neusis.music = {
        enable = lib.mkEnableOption "`neusis music`, which looks after a library of songs and a player's card";

        library = lib.mkOption {
          type = lib.types.str;
          default = "${config.home.homeDirectory}/Music";
          defaultText = lib.literalExpression ''"''${config.home.homeDirectory}/Music"'';
          description = "The folder that holds the songs.";
        };
      };

      config = lib.mkIf cfg.enable {
        neusis.cli.enable = true;
        home.packages = [ self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-music ];
        xdg.configFile."neusis/music.json".text = builtins.toJSON { inherit (cfg) library; };
      };
    };
}
