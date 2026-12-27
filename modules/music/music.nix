# `neusis music`: the tags and covers of a library of songs, filled in and refreshed (ADR-0055).
{ self, ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      packages.neusis-music = import ../cli/_package.nix { inherit pkgs; } {
        program = "music";
        name = "neusis-music";
        description = "Look after a library of songs: tags and covers";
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
        enable = lib.mkEnableOption "`neusis music`, which looks after a library of songs";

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
