# `neusis photos`: a camera's card into a library of events, checked and one way, with a second
# copy that decides when the card is safe to format (ADR-0055).
{ self, ... }:
{
  perSystem =
    { pkgs, ... }:
    {
      packages.neusis-photos = import ../cli/_package.nix { inherit pkgs; } {
        program = "photos";
        name = "neusis-photos";
        description = "Import a camera's card into events, with a second copy";
      };
    };

  flake.homeModules.photos =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      cfg = config.neusis.photos;
    in
    {
      imports = [ self.homeModules.cli ];

      options.neusis.photos = {
        enable = lib.mkEnableOption "`neusis photos`, which imports a camera's card";

        library = lib.mkOption {
          type = lib.types.str;
          default = "${config.home.homeDirectory}/Pictures";
          defaultText = lib.literalExpression ''"''${config.home.homeDirectory}/Pictures"'';
          description = "The folder that holds the events, a folder each: `2026-08-28 - Raksha bandhan`.";
        };

        backup = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          example = "/Users/al/Library/CloudStorage/GoogleDrive-al@example.com/My Drive/photography";
          description = ''
            The folder of the second copies: another disk, or a folder a cloud's app uploads. No card is
            called safe to format without one.
          '';
        };
      };

      config = lib.mkIf cfg.enable {
        neusis.cli.enable = true;
        home.packages = [ self.packages.${pkgs.stdenv.hostPlatform.system}.neusis-photos ];
        xdg.configFile."neusis/photos.json".text = builtins.toJSON (
          { inherit (cfg) library; } // lib.optionalAttrs (cfg.backup != null) { inherit (cfg) backup; }
        );
      };
    };
}
