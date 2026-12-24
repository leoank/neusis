# The descriptions of a machine's and a user's options, as { machine = { <option> = <text>; };
# user = …; }: what the wizard shows. v2/schema.json is this, and a test of modules/cli holds the
# two together. After changing modules/core/schema.nix:
#
#   nix eval --json .#neusis.lib.cli.schema > cli/internal/schema/v2/schema.json
{ lib, flake-parts-lib }:
let
  options =
    (lib.evalModules {
      modules = [ (import ../../../modules/core/schema.nix { inherit lib flake-parts-lib; }) ];
    }).options;
  under = o: o.type.nestedTypes.elemType.getSubOptions [ ];
  neusis = (options.flake.type.getSubOptions [ ]).neusis.type.getSubOptions [ ];

  # one line
  clean = s: lib.concatStringsSep " " (lib.filter (x: x != "") (lib.splitString "\n" s));
  texts =
    opts:
    lib.mapAttrs (_: o: clean (o.description or "")) (
      lib.filterAttrs (n: o: n != "_module" && lib.isOption o) opts
    );
in
{
  machine = texts (under (under neusis.labs).machines);
  user = texts (under neusis.users);
}
